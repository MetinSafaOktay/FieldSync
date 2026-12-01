-- Row level security
--
-- Technicians only see work orders assigned to them, plus the customer and
-- child rows (checklist, notes, attachments) of those work orders.
-- Dispatchers see and manage everything.
-- Field-level write rules for technicians are enforced later by the sync RPC.

-- ---------------------------------------------------------------------------
-- Helpers (security definer so policies don't recurse through RLS)
-- ---------------------------------------------------------------------------

create or replace function public.current_user_role()
returns public.user_role
language sql
stable
security definer
set search_path = ''
as $$
  select role from public.profiles where id = (select auth.uid());
$$;

create or replace function public.is_dispatcher()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(public.current_user_role() = 'dispatcher', false);
$$;

create or replace function public.can_access_work_order(p_work_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_dispatcher() or exists (
    select 1 from public.work_orders
    where id = p_work_order_id and assigned_to = (select auth.uid())
  );
$$;

alter table public.profiles          enable row level security;
alter table public.customers         enable row level security;
alter table public.work_orders       enable row level security;
alter table public.checklist_items   enable row level security;
alter table public.work_order_notes  enable row level security;
alter table public.attachments       enable row level security;

-- ---------------------------------------------------------------------------
-- profiles
-- ---------------------------------------------------------------------------

create policy "profiles: read own or dispatcher"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()) or public.is_dispatcher());

create policy "profiles: update own"
  on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()) and role = public.current_user_role());

create policy "profiles: dispatcher manages"
  on public.profiles for all to authenticated
  using (public.is_dispatcher())
  with check (public.is_dispatcher());

-- ---------------------------------------------------------------------------
-- customers
-- ---------------------------------------------------------------------------

create policy "customers: read if linked to an accessible work order"
  on public.customers for select to authenticated
  using (
    public.is_dispatcher() or exists (
      select 1 from public.work_orders wo
      where wo.customer_id = customers.id
        and wo.assigned_to = (select auth.uid())
    )
  );

create policy "customers: dispatcher manages"
  on public.customers for all to authenticated
  using (public.is_dispatcher())
  with check (public.is_dispatcher());

-- ---------------------------------------------------------------------------
-- work_orders
-- ---------------------------------------------------------------------------

create policy "work_orders: read assigned or dispatcher"
  on public.work_orders for select to authenticated
  using (assigned_to = (select auth.uid()) or public.is_dispatcher());

create policy "work_orders: technician updates assigned"
  on public.work_orders for update to authenticated
  using (assigned_to = (select auth.uid()))
  with check (assigned_to = (select auth.uid()));

create policy "work_orders: dispatcher manages"
  on public.work_orders for all to authenticated
  using (public.is_dispatcher())
  with check (public.is_dispatcher());

-- ---------------------------------------------------------------------------
-- child tables: checklist_items, work_order_notes, attachments
-- ---------------------------------------------------------------------------

create policy "checklist_items: access via work order"
  on public.checklist_items for all to authenticated
  using (public.can_access_work_order(work_order_id))
  with check (public.can_access_work_order(work_order_id));

create policy "work_order_notes: read via work order"
  on public.work_order_notes for select to authenticated
  using (public.can_access_work_order(work_order_id));

create policy "work_order_notes: author writes"
  on public.work_order_notes for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and public.can_access_work_order(work_order_id)
  );

create policy "work_order_notes: author updates"
  on public.work_order_notes for update to authenticated
  using (author_id = (select auth.uid()))
  with check (
    author_id = (select auth.uid())
    and public.can_access_work_order(work_order_id)
  );

create policy "attachments: read via work order"
  on public.attachments for select to authenticated
  using (public.can_access_work_order(work_order_id));

create policy "attachments: creator writes"
  on public.attachments for insert to authenticated
  with check (
    created_by = (select auth.uid())
    and public.can_access_work_order(work_order_id)
  );

create policy "attachments: creator updates"
  on public.attachments for update to authenticated
  using (created_by = (select auth.uid()))
  with check (
    created_by = (select auth.uid())
    and public.can_access_work_order(work_order_id)
  );
