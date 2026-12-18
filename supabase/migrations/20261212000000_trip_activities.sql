begin;

create table public.trip_activities (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references public.trips(id) on delete cascade,
  name text not null check (length(trim(name)) between 1 and 160),
  activity_date date not null,
  created_at timestamptz not null default now()
);

create index trip_activities_by_date
  on public.trip_activities (trip_id, activity_date, created_at, id);
alter table public.trip_activities enable row level security;
revoke all on public.trip_activities from public, anon, authenticated;
grant select on public.trip_activities to authenticated;
grant insert (id, trip_id, name, activity_date)
  on public.trip_activities to authenticated;

create policy "Read activities for own trips" on public.trip_activities
  for select to authenticated using (
    exists (select 1 from public.trips t
            where t.id = trip_id and t.owner_id = (select auth.uid()))
  );
create policy "Add activities to own trips" on public.trip_activities
  for insert to authenticated with check (
    exists (select 1 from public.trips t
            where t.id = trip_id and t.owner_id = (select auth.uid()))
  );

commit;
