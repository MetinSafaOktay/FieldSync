-- Run with: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select plan(17);

-- Act as technician Ayşe (see seed.sql).
set local role authenticated;
set local request.jwt.claims to
  '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}';

create temporary table r (name text primary key, result jsonb) on commit drop;

create or replace function pg_temp.change(
  p_change_id text, p_table text, p_op text, p_row_id text,
  p_base int, p_fields jsonb
) returns jsonb language sql as $$
  select jsonb_build_object(
    'change_id', p_change_id, 'table', p_table, 'op', p_op,
    'row_id', p_row_id, 'base_version', p_base, 'fields', p_fields);
$$;

-- ------------------------------------------------------------ applied
insert into r select 'start', public.push_changes(jsonb_build_array(
  pg_temp.change('c0000000-0000-0000-0000-000000000001', 'work_orders', 'update',
    'b0000000-0000-0000-0000-000000000001', 1,
    '{"status": "en_route"}'))) -> 0;

select is((select result ->> 'status' from r where name = 'start'), 'applied',
  'a valid status change is applied');
select is((select result -> 'row' ->> 'version' from r where name = 'start'), '2',
  'the applied row carries the new server version');

-- ------------------------------------------------------------ replay
select is(
  public.push_changes(jsonb_build_array(
    pg_temp.change('c0000000-0000-0000-0000-000000000001', 'work_orders', 'update',
      'b0000000-0000-0000-0000-000000000001', 1, '{"status": "en_route"}'))) -> 0,
  (select result from r where name = 'start'),
  'replaying a change returns the original result');
select is(
  (select version from public.work_orders
   where id = 'b0000000-0000-0000-0000-000000000001'),
  2, 'replaying a change does not apply it twice');

-- ------------------------------------------------------------ conflict
insert into r select 'stale', public.push_changes(jsonb_build_array(
  pg_temp.change('c0000000-0000-0000-0000-000000000002', 'work_orders', 'update',
    'b0000000-0000-0000-0000-000000000001', 1,
    '{"status": "in_progress"}'))) -> 0;

select is((select result ->> 'status' from r where name = 'stale'), 'conflict',
  'a change against an old version is a conflict');
select is((select result -> 'row' ->> 'status' from r where name = 'stale'), 'en_route',
  'a conflict returns the current server row');

-- ------------------------------------------------------------ rejections
select is(
  public.push_changes(jsonb_build_array(
    pg_temp.change('c0000000-0000-0000-0000-000000000003', 'work_orders', 'update',
      'b0000000-0000-0000-0000-000000000001', 2, '{"title": "hacked"}'))) -> 0 ->> 'error',
  'column title is not writable',
  'dispatcher-owned columns are rejected');

select matches(
  public.push_changes(jsonb_build_array(
    pg_temp.change('c0000000-0000-0000-0000-000000000004', 'work_orders', 'update',
      'b0000000-0000-0000-0000-000000000001', 2, '{"status": "completed"}'))) -> 0 ->> 'error',
  'invalid status transition',
  'skipping the in-progress step is rejected');

select is(
  public.push_changes(jsonb_build_array(
    pg_temp.change('c0000000-0000-0000-0000-000000000005', 'work_orders', 'update',
      'b0000000-0000-0000-0000-000000000004', 1, '{"status": "en_route"}'))) -> 0 ->> 'error',
  'not_found',
  'work orders of other technicians are invisible');

select is(
  public.push_changes(jsonb_build_array(
    pg_temp.change('c0000000-0000-0000-0000-000000000006', 'customers', 'update',
      'a0000000-0000-0000-0000-000000000001', 1, '{"name": "x"}'))) -> 0 ->> 'status',
  'rejected',
  'tables outside the protocol are rejected');

select is(
  (select count(*)::int from public.applied_changes),
  1, 'only applied changes are logged');

-- ------------------------------------------------------------ batches
select is(
  (select jsonb_agg(e ->> 'status') from jsonb_array_elements(
    public.push_changes(jsonb_build_array(
      pg_temp.change('c0000000-0000-0000-0000-000000000007', 'work_orders', 'update',
        'b0000000-0000-0000-0000-000000000001', 2, '{"title": "nope"}'),
      pg_temp.change('c0000000-0000-0000-0000-000000000008', 'work_orders', 'update',
        'b0000000-0000-0000-0000-000000000001', 2,
        '{"status": "in_progress", "started_at": "2026-12-01T09:05:00Z"}')))) e),
  '["rejected", "applied"]'::jsonb,
  'one rejected change does not block the rest of the batch');

-- ------------------------------------------------------------ checklist
select is(
  public.push_changes(jsonb_build_array(
    pg_temp.change('c0000000-0000-0000-0000-000000000009', 'checklist_items', 'update',
      (select id::text from public.checklist_items
       where work_order_id = 'b0000000-0000-0000-0000-000000000001' and position = 0),
      1, '{"is_done": true, "done_at": "2026-12-01T09:10:00Z"}'))) -> 0 -> 'row' ->> 'is_done',
  'true',
  'technicians can tick checklist items');

-- ------------------------------------------------------------ notes
select is(
  public.push_changes(jsonb_build_array(
    pg_temp.change('c0000000-0000-0000-0000-00000000000a', 'work_order_notes', 'insert',
      'd0000000-0000-0000-0000-000000000001', null,
      '{"work_order_id": "b0000000-0000-0000-0000-000000000001", "body": "Compressor replaced"}'
    ))) -> 0 -> 'row' ->> 'author_id',
  '11111111-1111-1111-1111-111111111111',
  'notes are created with the caller as author');

select is(
  public.push_changes(jsonb_build_array(
    pg_temp.change('c0000000-0000-0000-0000-00000000000b', 'work_order_notes', 'insert',
      'd0000000-0000-0000-0000-000000000002', null,
      '{"work_order_id": "b0000000-0000-0000-0000-000000000004", "body": "not mine"}'
    ))) -> 0 ->> 'status',
  'rejected',
  'notes cannot be added to other technicians'' work orders');

-- ------------------------------------------------------------ direct writes
select throws_ok(
  $$update public.work_orders set title = 'direct'
    where id = 'b0000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'the write guard also blocks direct table updates');

select throws_ok(
  $$delete from public.checklist_items
    where work_order_id = 'b0000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'technicians cannot delete checklist items');

select * from finish();
rollback;
