-- The dispatcher board shows customer names; publish customer changes so a
-- renamed customer updates on every open board. Row level security applies
-- to the feed as for the other tables.

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.customers;
  end if;
end;
$$;
