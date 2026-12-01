-- Technician write guards
--
-- Row level security decides WHICH rows a technician may write; these
-- triggers decide WHAT they may change in them. They apply to every write
-- path (REST, RPC, realtime), so the push RPC cannot be bypassed.
--
-- Dispatchers and the service role (no auth.uid()) are not restricted.

create or replace function public.is_restricted_writer()
returns boolean
language sql
stable
as $$
  select (select auth.uid()) is not null and not public.is_dispatcher();
$$;

-- ---------------------------------------------------------------------------
-- Work order status flow
-- ---------------------------------------------------------------------------

create or replace function public.is_valid_technician_transition(
  old_status public.work_order_status,
  new_status public.work_order_status
)
returns boolean
language sql
immutable
as $$
  select old_status = new_status or (old_status, new_status) in (
    ('assigned'::public.work_order_status, 'en_route'::public.work_order_status),
    ('assigned', 'in_progress'),
    ('en_route', 'in_progress'),
    ('in_progress', 'completed')
  );
$$;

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

  return new;
end;
$$;

create trigger work_orders_guard_write
  before insert or update or delete on public.work_orders
  for each row execute function public.guard_work_order_write();

-- ---------------------------------------------------------------------------
-- Checklist: technicians tick items, they don't edit the list itself
-- ---------------------------------------------------------------------------

create or replace function public.guard_checklist_write()
returns trigger
language plpgsql
as $$
begin
  if not public.is_restricted_writer() then
    return coalesce(new, old);
  end if;

  if tg_op <> 'UPDATE' then
    raise exception 'technicians cannot % checklist items', lower(tg_op)
      using errcode = '42501';
  end if;

  if (new.work_order_id, new.label, new.position, new.deleted_at)
     is distinct from
     (old.work_order_id, old.label, old.position, old.deleted_at) then
    raise exception 'technicians may only tick checklist items'
      using errcode = '42501';
  end if;

  return new;
end;
$$;

create trigger checklist_items_guard_write
  before insert or update or delete on public.checklist_items
  for each row execute function public.guard_checklist_write();

-- ---------------------------------------------------------------------------
-- Notes: authorship and creation time cannot be rewritten
-- ---------------------------------------------------------------------------

create or replace function public.guard_note_write()
returns trigger
language plpgsql
as $$
begin
  if tg_op = 'UPDATE' and (new.author_id, new.work_order_id)
     is distinct from (old.author_id, old.work_order_id) then
    raise exception 'note author and work order are immutable'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

create trigger work_order_notes_guard_write
  before update on public.work_order_notes
  for each row execute function public.guard_note_write();
