begin;

create table public.packing_items (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references public.trips(id) on delete cascade,
  name text not null check (length(trim(name)) between 1 and 120),
  packed boolean not null default false,
  created_at timestamptz not null default now()
);
create index packing_items_by_trip on public.packing_items (trip_id, created_at, id);
alter table public.packing_items enable row level security;
revoke all on public.packing_items from public, anon, authenticated;
grant select, insert (id, trip_id, name), update (packed)
  on public.packing_items to authenticated;

create policy "Packing lists belong to trip owners" on public.packing_items
  for all to authenticated using (exists (
    select 1 from public.trips t
    where t.id = packing_items.trip_id and t.owner_id = (select auth.uid())
  ));

commit;
