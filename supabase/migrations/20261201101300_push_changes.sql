-- push_changes: the write side of the sync protocol
--
-- The client sends a batch of changes from its outbox:
--   {
--     "change_id":    uuid,   -- idempotency key, generated on the device
--     "table":        text,
--     "op":           "insert" | "update" | "delete",
--     "row_id":       uuid,
--     "base_version": int,    -- version the change was made against (update/delete)
--     "fields":       object  -- changed columns only
--   }
--
-- Every change gets one result, in order:
--   applied   -> "row" holds the new server row (with its new version)
--   conflict  -> the row changed on the server since base_version;
--                "row" holds the current server row for the client to resolve
--   rejected  -> not allowed or invalid; "error" explains why
--
-- Each change runs in its own savepoint: one failure never blocks the rest.
-- The function is SECURITY INVOKER, so row level security and the write
-- guard triggers apply exactly as for direct writes.

create table public.applied_changes (
  change_id   uuid primary key,
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  result      jsonb not null,
  applied_at  timestamptz not null default now()
);

alter table public.applied_changes enable row level security;

create policy "applied_changes: own"
  on public.applied_changes for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- Columns a client may send, per table and operation.
create or replace function public.sync_writable_columns(p_table text, p_op text)
returns text[]
language sql
immutable
as $$
  select case
    when p_table = 'work_orders' and p_op = 'update'
      then array['status', 'started_at', 'completed_at']
    when p_table = 'checklist_items' and p_op = 'update'
      then array['is_done', 'done_at']
    when p_table = 'work_order_notes' and p_op = 'insert'
      then array['work_order_id', 'body']
    when p_table = 'work_order_notes' and p_op in ('update', 'delete')
      then array['body']
    else null
  end;
$$;

create or replace function public.apply_sync_change(p_change jsonb)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_change_id uuid := (p_change ->> 'change_id')::uuid;
  v_table     text := p_change ->> 'table';
  v_op        text := p_change ->> 'op';
  v_row_id    uuid := (p_change ->> 'row_id')::uuid;
  v_base      int  := (p_change ->> 'base_version')::int;
  v_fields    jsonb := coalesce(p_change -> 'fields', '{}'::jsonb);
  v_allowed   text[] := public.sync_writable_columns(v_table, v_op);
  v_bad       text;
  v_cols      text;
  v_current   jsonb;
  v_row       jsonb;
begin
  if v_allowed is null then
    return jsonb_build_object('change_id', v_change_id, 'status', 'rejected',
      'error', format('%s on %s is not supported', v_op, v_table));
  end if;

  select k into v_bad
  from jsonb_object_keys(v_fields) k
  where k <> all (v_allowed)
  limit 1;
  if v_bad is not null then
    return jsonb_build_object('change_id', v_change_id, 'status', 'rejected',
      'error', format('column %s is not writable', v_bad));
  end if;

  -- ---------------------------------------------------------------- insert
  if v_op = 'insert' then
    -- Only notes can be created by technicians.
    insert into public.work_order_notes (id, work_order_id, author_id, body)
    values (
      v_row_id,
      (v_fields ->> 'work_order_id')::uuid,
      (select auth.uid()),
      v_fields ->> 'body'
    )
    on conflict (id) do nothing
    returning to_jsonb(work_order_notes.*) into v_row;

    if v_row is null then
      select to_jsonb(n.*) into v_current
      from public.work_order_notes n where n.id = v_row_id;
      return jsonb_build_object('change_id', v_change_id, 'status', 'conflict',
        'row', v_current);
    end if;

    return jsonb_build_object('change_id', v_change_id, 'status', 'applied',
      'row', v_row);
  end if;

  -- ------------------------------------------------------- update / delete
  execute format(
    'select to_jsonb(t.*) from public.%I t where t.id = $1 for update', v_table
  ) into v_current using v_row_id;

  if v_current is null then
    return jsonb_build_object('change_id', v_change_id, 'status', 'rejected',
      'error', 'not_found');
  end if;

  if (v_current ->> 'version')::int is distinct from v_base then
    return jsonb_build_object('change_id', v_change_id, 'status', 'conflict',
      'row', v_current);
  end if;

  if v_op = 'delete' then
    execute format(
      'update public.%I t set deleted_at = now() where t.id = $1
       returning to_jsonb(t.*)', v_table
    ) into v_row using v_row_id;
  else
    select string_agg(quote_ident(k), ', ') into v_cols
    from jsonb_object_keys(v_fields) k;

    if v_cols is null then
      return jsonb_build_object('change_id', v_change_id, 'status', 'applied',
        'row', v_current);
    end if;

    execute format(
      'update public.%1$I t set (%2$s) = (select %2$s from jsonb_populate_record(null::public.%1$I, $1))
       where t.id = $2 returning to_jsonb(t.*)',
      v_table, v_cols
    ) into v_row using v_fields, v_row_id;
  end if;

  if v_row is null then
    -- Visible but not writable under row level security.
    return jsonb_build_object('change_id', v_change_id, 'status', 'rejected',
      'error', 'forbidden');
  end if;

  return jsonb_build_object('change_id', v_change_id, 'status', 'applied',
    'row', v_row);
end;
$$;

create or replace function public.push_changes(changes jsonb)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_change  jsonb;
  v_result  jsonb;
  v_results jsonb := '[]'::jsonb;
begin
  if (select auth.uid()) is null then
    raise exception 'authentication required' using errcode = '42501';
  end if;

  for v_change in select * from jsonb_array_elements(changes)
  loop
    -- Replayed batch (e.g. the response was lost): answer from the log.
    select a.result into v_result
    from public.applied_changes a
    where a.change_id = (v_change ->> 'change_id')::uuid;

    if v_result is null then
      begin
        v_result := public.apply_sync_change(v_change);
      exception when others then
        v_result := jsonb_build_object(
          'change_id', v_change ->> 'change_id',
          'status', 'rejected',
          'error', sqlerrm
        );
      end;

      if v_result ->> 'status' = 'applied' then
        insert into public.applied_changes (change_id, result)
        values ((v_change ->> 'change_id')::uuid, v_result);
      end if;
    end if;

    v_results := v_results || jsonb_build_array(v_result);
  end loop;

  return v_results;
end;
$$;

revoke execute on function public.push_changes(jsonb) from anon, public;
grant execute on function public.push_changes(jsonb) to authenticated;
