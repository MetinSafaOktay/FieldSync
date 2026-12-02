-- Technician accounts for the dispatcher panel
--
-- Creating, deactivating and resetting accounts needs the Auth admin API and
-- runs in the `manage-technicians` edge function. This migration adds the
-- read side: dispatchers list technicians together with their sign-in email
-- (which lives in auth.users, out of reach of the API roles).

create or replace function public.list_technicians()
returns table (
  id               uuid,
  full_name        text,
  phone            text,
  email            text,
  active           boolean,
  version          integer,
  open_work_orders integer
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_dispatcher() then
    raise exception 'only dispatchers can list technicians'
      using errcode = '42501';
  end if;

  return query
  select
    p.id,
    p.full_name,
    p.phone,
    u.email::text,
    p.deleted_at is null,
    p.version,
    (
      select count(*)::int from public.work_orders w
      where w.assigned_to = p.id
        and w.deleted_at is null
        and w.status not in ('completed', 'cancelled')
    )
  from public.profiles p
  join auth.users u on u.id = p.id
  where p.role = 'technician'
  order by p.full_name;
end;
$$;

revoke execute on function public.list_technicians() from anon, public;
grant execute on function public.list_technicians() to authenticated;
