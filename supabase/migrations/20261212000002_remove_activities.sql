begin;

grant delete on public.trip_activities to authenticated;

create policy "Remove activities on own trips" on public.trip_activities
  for delete to authenticated
  using (exists (
    select 1 from public.trips t
    where t.id = trip_activities.trip_id and t.owner_id = (select auth.uid())
  ));

commit;
