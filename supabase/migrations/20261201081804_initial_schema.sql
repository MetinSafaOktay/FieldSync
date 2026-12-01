-- FieldSync initial schema
--
-- Sync conventions shared by every synced table:
--   id          uuid generated on the client, so rows created offline keep their id
--   version     incremented by the server on every write (optimistic concurrency)
--   updated_at  set by the server with clock_timestamp(); drives incremental pull
--   deleted_at  soft delete (tombstone) so deletions reach offline clients

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- Enums
-- ---------------------------------------------------------------------------

create type public.user_role as enum ('technician', 'dispatcher');

create type public.work_order_status as enum (
  'assigned',
  'en_route',
  'in_progress',
  'completed',
  'cancelled'
);

create type public.work_order_priority as enum ('low', 'normal', 'high', 'urgent');

create type public.attachment_kind as enum ('photo', 'signature');

-- ---------------------------------------------------------------------------
-- Sync bookkeeping trigger
-- ---------------------------------------------------------------------------

create or replace function public.touch_sync_columns()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := clock_timestamp();
  if tg_op = 'INSERT' then
    new.version := 1;
  else
    new.version := old.version + 1;
    new.created_at := old.created_at;
  end if;
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  full_name   text not null default '',
  role        public.user_role not null default 'technician',
  phone       text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  version     integer not null default 1,
  deleted_at  timestamptz
);

create table public.customers (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  phone       text,
  email       text,
  address     text not null,
  latitude    double precision,
  longitude   double precision,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  version     integer not null default 1,
  deleted_at  timestamptz
);

create table public.work_orders (
  id               uuid primary key default gen_random_uuid(),
  number           text not null unique,
  customer_id      uuid not null references public.customers (id),
  assigned_to      uuid references public.profiles (id),
  title            text not null,
  description      text not null default '',
  priority         public.work_order_priority not null default 'normal',
  status           public.work_order_status not null default 'assigned',
  scheduled_start  timestamptz,
  scheduled_end    timestamptz,
  started_at       timestamptz,
  completed_at     timestamptz,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  version          integer not null default 1,
  deleted_at       timestamptz,
  constraint work_orders_schedule_check
    check (scheduled_end is null or scheduled_start is null or scheduled_end >= scheduled_start)
);

create table public.checklist_items (
  id             uuid primary key default gen_random_uuid(),
  work_order_id  uuid not null references public.work_orders (id) on delete cascade,
  label          text not null,
  position       integer not null default 0,
  is_done        boolean not null default false,
  done_at        timestamptz,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  version        integer not null default 1,
  deleted_at     timestamptz
);

create table public.work_order_notes (
  id             uuid primary key default gen_random_uuid(),
  work_order_id  uuid not null references public.work_orders (id) on delete cascade,
  author_id      uuid not null references public.profiles (id),
  body           text not null,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  version        integer not null default 1,
  deleted_at     timestamptz
);

create table public.attachments (
  id             uuid primary key default gen_random_uuid(),
  work_order_id  uuid not null references public.work_orders (id) on delete cascade,
  kind           public.attachment_kind not null,
  storage_path   text not null unique,
  mime_type      text not null,
  size_bytes     bigint not null check (size_bytes >= 0),
  captured_at    timestamptz not null,
  created_by     uuid not null references public.profiles (id),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  version        integer not null default 1,
  deleted_at     timestamptz
);

-- ---------------------------------------------------------------------------
-- Triggers & indexes
-- ---------------------------------------------------------------------------

do $$
declare
  t text;
begin
  foreach t in array array[
    'profiles', 'customers', 'work_orders',
    'checklist_items', 'work_order_notes', 'attachments'
  ]
  loop
    execute format(
      'create trigger %1$s_touch_sync before insert or update on public.%1$s
         for each row execute function public.touch_sync_columns()',
      t
    );
    execute format(
      'create index %1$s_updated_at_idx on public.%1$s (updated_at)',
      t
    );
  end loop;
end;
$$;

create index work_orders_assigned_to_idx on public.work_orders (assigned_to);
create index work_orders_customer_id_idx on public.work_orders (customer_id);
create index checklist_items_work_order_id_idx on public.checklist_items (work_order_id);
create index work_order_notes_work_order_id_idx on public.work_order_notes (work_order_id);
create index attachments_work_order_id_idx on public.attachments (work_order_id);

-- ---------------------------------------------------------------------------
-- Profile bootstrap for new auth users
-- ---------------------------------------------------------------------------

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name', ''));
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();
