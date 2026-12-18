begin;

grant update (name, destination, start_date, end_date)
  on public.trips to authenticated;

drop policy if exists "Edit own trips" on public.trips;
create policy "Edit own trips" on public.trips
  for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

commit;
