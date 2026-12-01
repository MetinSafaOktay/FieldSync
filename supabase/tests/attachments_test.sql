-- Run with: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select plan(9);

-- Act as technician Ayşe (see seed.sql).
set local role authenticated;
set local request.jwt.claims to
  '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}';

create or replace function pg_temp.upload(p_name text) returns void
language sql as $$
  insert into storage.objects (bucket_id, name, owner, metadata)
  values ('attachments', p_name,
          '11111111-1111-1111-1111-111111111111',
          '{"mimetype": "image/png", "size": 10}');
$$;

create or replace function pg_temp.attach(
  p_change text, p_id text, p_work_order text, p_path text, p_kind text
) returns jsonb language sql as $$
  select public.push_changes(jsonb_build_array(jsonb_build_object(
    'change_id', p_change, 'table', 'attachments', 'op', 'insert',
    'row_id', p_id, 'base_version', null,
    'fields', jsonb_build_object(
      'work_order_id', p_work_order, 'kind', p_kind,
      'storage_path', p_path, 'mime_type', 'image/png',
      'size_bytes', 10, 'captured_at', '2026-12-01T09:30:00Z')))) -> 0;
$$;

create or replace function pg_temp.status(p_change text, p_base int, p_status text)
returns jsonb language sql as $$
  select public.push_changes(jsonb_build_array(jsonb_build_object(
    'change_id', p_change, 'table', 'work_orders', 'op', 'update',
    'row_id', 'b0000000-0000-0000-0000-000000000001',
    'base_version', p_base,
    'fields', jsonb_build_object('status', p_status)))) -> 0;
$$;

-- ------------------------------------------------------------ storage
select lives_ok(
  $$select pg_temp.upload('b0000000-0000-0000-0000-000000000001/e1.png')$$,
  'technicians upload files of their own work orders');

select throws_ok(
  $$select pg_temp.upload('b0000000-0000-0000-0000-000000000004/e2.png')$$,
  '42501', null,
  'technicians cannot upload into other work orders');

-- ------------------------------------------------------------ rows
select is(
  pg_temp.attach('c1000000-0000-0000-0000-000000000001',
    'e0000000-0000-0000-0000-000000000009',
    'b0000000-0000-0000-0000-000000000001',
    'b0000000-0000-0000-0000-000000000001/missing.png', 'photo') ->> 'error',
  'file not uploaded',
  'a row cannot point to a file that was never uploaded');

select is(
  pg_temp.attach('c1000000-0000-0000-0000-000000000002',
    'e0000000-0000-0000-0000-000000000008',
    'b0000000-0000-0000-0000-000000000002',
    'b0000000-0000-0000-0000-000000000001/e1.png', 'photo') ->> 'error',
  'storage path does not belong to the work order',
  'a row cannot borrow a file of another work order');

select is(
  pg_temp.attach('c1000000-0000-0000-0000-000000000003',
    'e0000000-0000-0000-0000-000000000001',
    'b0000000-0000-0000-0000-000000000001',
    'b0000000-0000-0000-0000-000000000001/e1.png', 'photo') -> 'row' ->> 'created_by',
  '11111111-1111-1111-1111-111111111111',
  'uploaded files are recorded with the caller as creator');

-- ------------------------------------------------------------ signature rule
select is(pg_temp.status('c1000000-0000-0000-0000-000000000004', 1, 'in_progress') ->> 'status',
  'applied', 'work can start without a signature');

select is(pg_temp.status('c1000000-0000-0000-0000-000000000005', 2, 'completed') ->> 'error',
  'signature required', 'completing needs a customer signature');

select pg_temp.upload('b0000000-0000-0000-0000-000000000001/sig.png');
select is(
  pg_temp.attach('c1000000-0000-0000-0000-000000000006',
    'e0000000-0000-0000-0000-000000000002',
    'b0000000-0000-0000-0000-000000000001',
    'b0000000-0000-0000-0000-000000000001/sig.png', 'signature') ->> 'status',
  'applied', 'the signature is recorded');

select is(pg_temp.status('c1000000-0000-0000-0000-000000000007', 2, 'completed') ->> 'status',
  'applied', 'with a signature the work order can be completed');

select * from finish();
rollback;
