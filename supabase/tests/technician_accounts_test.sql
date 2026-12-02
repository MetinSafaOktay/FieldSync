-- Run with: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select plan(5);

-- Act as dispatcher Deniz (see seed.sql).
set local role authenticated;
set local request.jwt.claims to
  '{"sub": "33333333-3333-3333-3333-333333333333", "role": "authenticated"}';

select ok(
  (select array_agg(email) from public.list_technicians())
    @> array['tech.ayse@fieldsync.test', 'tech.omar@fieldsync.test']
  and not exists (
    select 1 from public.list_technicians() where email = 'dispatch@fieldsync.test'
  ),
  'dispatchers see every technician with their sign-in email, and only technicians');

select is(
  (select open_work_orders from public.list_technicians()
   where email = 'tech.ayse@fieldsync.test'),
  3, 'open work orders are counted per technician');

update public.work_orders set status = 'cancelled' where number = 'WO-1003';
select is(
  (select open_work_orders from public.list_technicians()
   where email = 'tech.ayse@fieldsync.test'),
  2, 'closed work orders are not counted');

update public.profiles set deleted_at = now()
where id = '22222222-2222-2222-2222-222222222222';
select is(
  (select active from public.list_technicians()
   where email = 'tech.omar@fieldsync.test'),
  false, 'deactivated technicians stay listed as inactive');

-- ------------------------------------------------------------ technician
set local request.jwt.claims to
  '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}';

select throws_ok(
  $$select * from public.list_technicians()$$,
  '42501', 'only dispatchers can list technicians',
  'technicians cannot list accounts');

select * from finish();
rollback;
