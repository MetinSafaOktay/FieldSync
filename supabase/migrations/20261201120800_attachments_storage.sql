-- Photos and signatures
--
-- Files live in the private `attachments` storage bucket under
--   {work_order_id}/{attachment_id}.{ext}
-- and are described by rows in public.attachments, created through
-- push_changes once the file is uploaded.
--
-- Completing a work order requires a customer signature.

-- ---------------------------------------------------------------------------
-- Bucket and storage policies
-- ---------------------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'attachments', 'attachments', false,
  10 * 1024 * 1024,
  array['image/jpeg', 'image/png']
)
on conflict (id) do nothing;

-- The first folder of the object name is the work order id.
create or replace function public.attachment_work_order(p_name text)
returns uuid
language sql
immutable
as $$
  select case
    when (storage.foldername(p_name))[1] ~ '^[0-9a-f-]{36}$'
      then (storage.foldername(p_name))[1]::uuid
  end;
$$;

create policy "attachments bucket: read via work order"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'attachments'
    and public.can_access_work_order(public.attachment_work_order(name))
  );

-- Upload only; files are immutable (no update/delete policy for technicians).
create policy "attachments bucket: upload via work order"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'attachments'
    and public.can_access_work_order(public.attachment_work_order(name))
  );

-- ---------------------------------------------------------------------------
-- Attachment rows through the sync protocol
-- ---------------------------------------------------------------------------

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
    when p_table = 'attachments' and p_op = 'insert'
      then array['work_order_id', 'kind', 'storage_path', 'mime_type',
                 'size_bytes', 'captured_at']
    else null
  end;
$$;

-- Creates a row for an insert change. Returns null if the id already exists.
create or replace function public.sync_insert(
  p_table text,
  p_row_id uuid,
  p_fields jsonb
)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_row jsonb;
  v_work_order uuid := (p_fields ->> 'work_order_id')::uuid;
  v_path text := p_fields ->> 'storage_path';
begin
  if p_table = 'work_order_notes' then
    insert into public.work_order_notes (id, work_order_id, author_id, body)
    values (p_row_id, v_work_order, (select auth.uid()), p_fields ->> 'body')
    on conflict (id) do nothing
    returning to_jsonb(work_order_notes.*) into v_row;
    return v_row;
  end if;

  if p_table = 'attachments' then
    -- The row may only describe a file of this work order that was uploaded.
    if public.attachment_work_order(v_path) is distinct from v_work_order then
      raise exception 'storage path does not belong to the work order'
        using errcode = '22023';
    end if;
    if not exists (
      select 1 from storage.objects o
      where o.bucket_id = 'attachments' and o.name = v_path
    ) then
      raise exception 'file not uploaded' using errcode = '22023';
    end if;

    insert into public.attachments (
      id, work_order_id, kind, storage_path, mime_type, size_bytes,
      captured_at, created_by
    )
    values (
      p_row_id, v_work_order,
      (p_fields ->> 'kind')::public.attachment_kind,
      v_path,
      p_fields ->> 'mime_type',
      (p_fields ->> 'size_bytes')::bigint,
      (p_fields ->> 'captured_at')::timestamptz,
      (select auth.uid())
    )
    on conflict (id) do nothing
    returning to_jsonb(attachments.*) into v_row;
    return v_row;
  end if;

  raise exception 'insert into % is not supported', p_table;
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
    v_row := public.sync_insert(v_table, v_row_id, v_fields);

    if v_row is null then
      execute format('select to_jsonb(t.*) from public.%I t where t.id = $1',
        v_table) into v_current using v_row_id;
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

-- ---------------------------------------------------------------------------
-- Completion needs a customer signature
-- ---------------------------------------------------------------------------

create or replace function public.guard_work_order_write()
returns trigger
language plpgsql
as $$
begin
  if not public.is_restricted_writer() then
    return new;
  end if;

  if tg_op <> 'UPDATE' then
    raise exception 'technicians cannot % work orders', lower(tg_op)
      using errcode = '42501';
  end if;

  if (new.number, new.customer_id, new.assigned_to, new.title,
      new.description, new.priority, new.scheduled_start, new.scheduled_end,
      new.deleted_at)
     is distinct from
     (old.number, old.customer_id, old.assigned_to, old.title,
      old.description, old.priority, old.scheduled_start, old.scheduled_end,
      old.deleted_at) then
    raise exception 'technicians may only change status and its timestamps'
      using errcode = '42501';
  end if;

  if not public.is_valid_technician_transition(old.status, new.status) then
    raise exception 'invalid status transition % -> %', old.status, new.status
      using errcode = '22023';
  end if;

  if new.status = 'completed' and old.status <> 'completed' and not exists (
    select 1 from public.attachments a
    where a.work_order_id = new.id
      and a.kind = 'signature'
      and a.deleted_at is null
  ) then
    raise exception 'signature required' using errcode = '22023';
  end if;

  return new;
end;
$$;
