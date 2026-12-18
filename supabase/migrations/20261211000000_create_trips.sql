begin;

create table public.trips (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (length(trim(name)) between 1 and 120),
  destination text not null check (length(trim(destination)) between 1 and 160),
  start_date date,
  end_date date,
  created_at timestamptz not null default now(),
  check ((start_date is null and end_date is null) or
         (start_date is not null and end_date is not null and end_date >= start_date))
);

create index trips_owner_created_idx on public.trips (owner_id, created_at desc);
alter table public.trips enable row level security;
revoke all on public.trips from public, anon, authenticated;
grant select on public.trips to authenticated;
grant insert (id, owner_id, name, destination, start_date, end_date)
  on public.trips to authenticated;

create policy "Read own trips" on public.trips for select to authenticated
  using (owner_id = (select auth.uid()));
create policy "Create own trips" on public.trips for insert to authenticated
  with check (owner_id = (select auth.uid()));

commit;
