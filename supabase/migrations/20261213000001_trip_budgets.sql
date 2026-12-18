begin;

alter table public.trips add column budget_paise bigint
  check (budget_paise between 0 and 99999999999);
grant update (budget_paise) on public.trips to authenticated;

create table public.trip_expenses (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references public.trips(id) on delete cascade,
  name text not null check (length(trim(name)) between 1 and 120),
  amount_paise bigint not null check (amount_paise between 1 and 99999999999),
  created_at timestamptz not null default now()
);
create index trip_expenses_by_trip on public.trip_expenses (trip_id, created_at desc, id desc);
alter table public.trip_expenses enable row level security;
revoke all on public.trip_expenses from public, anon, authenticated;
grant select, insert (id, trip_id, name, amount_paise)
  on public.trip_expenses to authenticated;

create policy "Expenses belong to trip owners" on public.trip_expenses
  for all to authenticated using (exists (
    select 1 from public.trips t
    where t.id = trip_expenses.trip_id and t.owner_id = (select auth.uid())
  ));

create view public.trip_budget_summary with (security_invoker = true) as
  select t.id as trip_id, t.budget_paise,
         coalesce(sum(e.amount_paise), 0)::bigint as spent_paise
  from public.trips t left join public.trip_expenses e on e.trip_id = t.id
  group by t.id, t.budget_paise;
revoke all on public.trip_budget_summary from public, anon, authenticated;
grant select on public.trip_budget_summary to authenticated;

commit;
