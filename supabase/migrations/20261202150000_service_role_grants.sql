-- Table privileges for the service role
--
-- Like anon/authenticated (see 20261202090000_table_grants), newer hosted
-- projects don't grant the app's tables to service_role by default. Server
-- side code such as the manage-technicians edge function acts as
-- service_role and needs plain DML; it bypasses row level security by
-- design and is only reachable after its own role check.

grant select, insert, update, delete on table
  public.profiles,
  public.customers,
  public.work_orders,
  public.checklist_items,
  public.work_order_notes,
  public.attachments,
  public.applied_changes
to service_role;

grant usage on sequence public.work_order_number_seq to service_role;
