-- Explicit table privileges for the API roles
--
-- The local stack grants everything in `public` to anon and authenticated
-- through default privileges, but newer hosted projects do not. Grant the
-- app's tables explicitly so both environments behave the same: signed-in
-- users get plain DML and row level security plus the write guard triggers
-- decide which rows and columns they may touch; anonymous callers get
-- nothing.

revoke all on table
  public.profiles,
  public.customers,
  public.work_orders,
  public.checklist_items,
  public.work_order_notes,
  public.attachments,
  public.applied_changes
from anon;

grant select, insert, update, delete on table
  public.profiles,
  public.customers,
  public.work_orders,
  public.checklist_items,
  public.work_order_notes,
  public.attachments,
  public.applied_changes
to authenticated;
