-- Run with: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select plan(13);

create temporary table r (name text primary key, wo public.work_orders) on commit drop;
grant all on r to authenticated;

-- Act as dispatcher Deniz (see seed.sql).
set local role authenticated;
set local request.jwt.claims to
  '{"sub": "33333333-3333-3333-3333-333333333333", "role": "authenticated"}';

-- ------------------------------------------------------------ create
insert into r select 'new', public.create_work_order(
  p_customer_id => 'a0000000-0000-0000-0000-000000000002',
  p_title => '  Dock door sensor  ',
  p_priority => 'high',
  p_assigned_to => '22222222-2222-2222-2222-222222222222',
  p_checklist => array['Check wiring', '  ', 'Test door cycle']);

-- Sequences are not transactional, so earlier runs may have used numbers.
select ok(
  (select substring((wo).number from '^WO-(\d+)$')::int > 1004 from r where name = 'new'),
  'numbers continue after the existing work orders');
select is((select (wo).title from r where name = 'new'), 'Dock door sensor',
  'the title is trimmed');
select is((select (wo).status from r where name = 'new'), 'assigned'::public.work_order_status,
  'new work orders start as assigned');
select is(
  (select array_agg(label order by position) from public.checklist_items
   where work_order_id = (select (wo).id from r where name = 'new')),
  array['Check wiring', 'Test door cycle'],
  'checklist items are created in order, blank ones skipped');

select throws_ok(
  $$select public.create_work_order('a0000000-0000-0000-0000-000000000002', ' ')$$,
  '22023', 'title is required', 'a title is required');

select throws_ok(
  $$select public.create_work_order('a0000000-0000-0000-0000-000000000002', 'x',
      p_assigned_to => '33333333-3333-3333-3333-333333333333')$$,
  '22023', 'work orders can only be assigned to technicians',
  'work orders cannot be assigned to a dispatcher');

-- ------------------------------------------------------------ manage
update public.work_orders
set assigned_to = '11111111-1111-1111-1111-111111111111',
    title = 'Dock door sensor (east)'
where id = (select (wo).id from r where name = 'new');

select is(
  (select version from public.work_orders where id = (select (wo).id from r where name = 'new')),
  2, 'dispatcher edits bump the version');

select throws_ok(
  $$update public.work_orders set assigned_to = '33333333-3333-3333-3333-333333333333'
    where number = 'WO-1001'$$,
  '22023', 'work orders can only be assigned to technicians',
  'reassigning to a non-technician is rejected');

select lives_ok(
  $$update public.work_orders set status = 'cancelled' where number = 'WO-1002'$$,
  'dispatchers may cancel work orders');

-- ------------------------------------------------------------ technician
set local request.jwt.claims to
  '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}';

select throws_ok(
  $$select public.create_work_order('a0000000-0000-0000-0000-000000000001', 'x')$$,
  '42501', 'only dispatchers can create work orders',
  'technicians cannot create work orders');

select is(
  (select title from public.work_orders where id = (select (wo).id from r where name = 'new')),
  'Dock door sensor (east)',
  'the reassigned work order is visible to its new technician');

reset role;

-- ------------------------------------------------------------ realtime
select is(
  (select array_agg(tablename::text order by tablename) from pg_publication_tables
   where pubname = 'supabase_realtime' and schemaname = 'public'),
  array['attachments', 'checklist_items', 'customers', 'work_order_notes', 'work_orders'],
  'work order tables are published for realtime');

select is(
  (select count(*)::int from pg_publication_tables
   where pubname = 'supabase_realtime' and tablename in ('profiles', 'applied_changes')),
  0, 'profiles and the change log are not published');

select * from finish();
rollback;
