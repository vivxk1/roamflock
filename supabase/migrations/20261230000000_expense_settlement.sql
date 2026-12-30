begin;

-- Who paid each expense; null means the host paid.
alter table public.trip_expenses
  add column if not exists paid_by uuid references auth.users(id) on delete set null;

create table if not exists public.trip_expense_splits (
  id uuid primary key default gen_random_uuid(),
  expense_id uuid not null references public.trip_expenses(id) on delete cascade,
  trip_id uuid not null references public.trips(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  share_paise bigint not null check (share_paise > 0 and share_paise <= 99999999999),
  unique (expense_id, user_id)
);
create index if not exists trip_expense_splits_by_trip
  on public.trip_expense_splits (trip_id, expense_id);

create table if not exists public.trip_settlements (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references public.trips(id) on delete cascade,
  from_user uuid not null references auth.users(id) on delete cascade,
  to_user uuid not null references auth.users(id) on delete cascade,
  amount_paise bigint not null check (amount_paise > 0 and amount_paise <= 99999999999),
  note text check (length(trim(coalesce(note, ''))) <= 120),
  created_at timestamptz not null default now(),
  check (from_user <> to_user)
);
create index if not exists trip_settlements_by_trip
  on public.trip_settlements (trip_id, created_at desc, id desc);

alter table public.trip_expense_splits enable row level security;
alter table public.trip_settlements enable row level security;
revoke all on public.trip_expense_splits, public.trip_settlements
  from public, anon, authenticated;

-- Current members (host + joined guests, excluding removed guests): eligible for new splits.
create or replace function public._trip_split_members(p_trip uuid)
returns table (user_id uuid, name text)
language sql stable security definer set search_path = '' as $$
  select ids.user_id,
    coalesce(nullif(split_part(trim(u.raw_user_meta_data->>'full_name'), ' ', 1), ''), 'Traveller') as name
  from (
    select t.owner_id as user_id from public.trips t where t.id = p_trip
    union
    select tm.user_id from public.trip_members tm where tm.trip_id = p_trip
  ) ids
  join auth.users u on u.id = ids.user_id
  where not exists (
    select 1 from public.trip_member_removals r
    where r.trip_id = p_trip and r.user_id = ids.user_id
  );
$$;

-- Historical names include removed travellers so old balances stay visible.
create or replace function public._trip_split_names(p_trip uuid)
returns table (user_id uuid, name text)
language sql stable security definer set search_path = '' as $$
  select ids.user_id,
    coalesce(nullif(split_part(trim(u.raw_user_meta_data->>'full_name'), ' ', 1), ''), 'Traveller') as name
  from (
    select user_id from public._trip_split_members(p_trip)
    union
    select r.user_id from public.trip_member_removals r where r.trip_id = p_trip
  ) ids
  join auth.users u on u.id = ids.user_id;
$$;

create or replace function public.expense_splits_feed(p_trip uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select case when public._can_access_trip_group(p_trip) then jsonb_build_object(
    'is_host', exists (
      select 1 from public.trips t where t.id = p_trip and t.owner_id = auth.uid()
    ),
    'me', auth.uid()::text,
    'members', coalesce((
      select jsonb_agg(
        jsonb_build_object('user_id', m.user_id::text, 'name', m.name)
        order by m.name, m.user_id
      )
      from public._trip_split_members(p_trip) m
    ), '[]'::jsonb),
    'expenses', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', e.id::text,
          'name', e.name,
          'amount_paise', e.amount_paise,
          'paid_by', coalesce(e.paid_by, t.owner_id)::text,
          'paid_by_name', coalesce(pm.name, 'Traveller'),
          'splits', coalesce((
            select jsonb_agg(
              jsonb_build_object(
                'user_id', s.user_id::text,
                'name', sm.name,
                'share_paise', s.share_paise
              ) order by sm.name, s.user_id
            )
            from public.trip_expense_splits s
            join public._trip_split_names(p_trip) sm on sm.user_id = s.user_id
            where s.expense_id = e.id
          ), '[]'::jsonb)
        ) order by e.created_at desc, e.id desc
      )
      from public.trip_expenses e
      join public.trips t on t.id = e.trip_id
      left join public._trip_split_names(p_trip) pm
        on pm.user_id = coalesce(e.paid_by, t.owner_id)
      where e.trip_id = p_trip
    ), '[]'::jsonb),
    'settlements', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', st.id::text,
          'from_user', st.from_user::text,
          'from_name', fn.name,
          'to_user', st.to_user::text,
          'to_name', tn.name,
          'amount_paise', st.amount_paise,
          'note', coalesce(st.note, ''),
          'created_at', st.created_at
        ) order by st.created_at desc, st.id desc
      )
      from public.trip_settlements st
      join public._trip_split_names(p_trip) fn on fn.user_id = st.from_user
      join public._trip_split_names(p_trip) tn on tn.user_id = st.to_user
      where st.trip_id = p_trip
    ), '[]'::jsonb)
  ) else null end;
$$;

create or replace function public.set_expense_splits(
  p_expense uuid, p_paid_by uuid, p_splits jsonb
) returns void language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  v_trip uuid;
  v_amount bigint;
  v_owner uuid;
  v_paid_by uuid;
  v_item jsonb;
  v_user uuid;
  v_share bigint;
  v_seen uuid[] := '{}';
  v_total bigint := 0;
begin
  if caller is null then
    raise exception 'Sign in to edit expense splits.' using errcode='42501';
  end if;
  select e.trip_id, e.amount_paise, t.owner_id into v_trip, v_amount, v_owner
    from public.trip_expenses e join public.trips t on t.id = e.trip_id
    where e.id = p_expense for update of e;
  if v_trip is null or v_owner <> caller then
    raise exception 'Only the trip host can edit expense splits.' using errcode='42501';
  end if;
  v_paid_by := coalesce(p_paid_by, v_owner);
  if not exists (select 1 from public._trip_split_members(v_trip) where user_id = v_paid_by) then
    raise exception 'The payer must be a current trip member.' using errcode='P0001';
  end if;
  if p_splits is null or jsonb_typeof(p_splits) <> 'array' or jsonb_array_length(p_splits) < 1 then
    raise exception 'Choose at least one member to split this expense.' using errcode='P0001';
  end if;
  for v_item in select t.item from jsonb_array_elements(p_splits) as t(item) loop
    begin
      v_user := nullif(v_item->>'user_id', '')::uuid;
      v_share := nullif(v_item->>'share_paise', '')::bigint;
    exception when others then
      raise exception 'Each split needs a member and a valid amount.' using errcode='P0001';
    end;
    if v_user is null or v_share is null or v_share <= 0 then
      raise exception 'Each split needs a member and a positive amount.' using errcode='P0001';
    end if;
    if v_user = any(v_seen) then
      raise exception 'A member can appear only once in a split.' using errcode='P0001';
    end if;
    v_seen := v_seen || v_user;
    if not exists (select 1 from public._trip_split_members(v_trip) where user_id = v_user) then
      raise exception 'Splits can only include current trip members.' using errcode='P0001';
    end if;
    v_total := v_total + v_share;
    if v_total > v_amount then
      raise exception 'Split amounts must add up to the expense total.' using errcode='P0001';
    end if;
  end loop;
  if v_total <> v_amount then
    raise exception 'Split amounts must add up to the expense total.' using errcode='P0001';
  end if;
  update public.trip_expenses set paid_by = v_paid_by where id = p_expense;
  delete from public.trip_expense_splits where expense_id = p_expense;
  insert into public.trip_expense_splits (expense_id, trip_id, user_id, share_paise)
    select p_expense, v_trip,
      nullif(item->>'user_id', '')::uuid,
      (item->>'share_paise')::bigint
    from jsonb_array_elements(p_splits) as t(item);
end $$;

create or replace function public.record_trip_settlement(
  p_trip uuid, p_to_user uuid, p_amount_paise bigint, p_note text
) returns void language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  v_owner uuid;
  v_to uuid;
begin
  if caller is null or p_amount_paise is null or p_amount_paise <= 0 then
    raise exception 'Sign in and enter a positive settlement amount.' using errcode='P0001';
  end if;
  select t.owner_id into v_owner from public.trips t where t.id = p_trip;
  if v_owner is null or not public._can_access_trip_group(p_trip) then
    raise exception 'You are not in this trip group.' using errcode='42501';
  end if;
  v_to := coalesce(p_to_user, v_owner);
  if v_to = caller then
    raise exception 'Choose someone else to settle with.' using errcode='P0001';
  end if;
  if not exists (select 1 from public._trip_split_members(p_trip) where user_id = v_to) then
    raise exception 'Choose a current trip member to settle with.' using errcode='P0001';
  end if;
  insert into public.trip_settlements (trip_id, from_user, to_user, amount_paise, note)
  values (p_trip, caller, v_to, p_amount_paise, nullif(trim(coalesce(p_note, '')), ''));
end $$;

revoke all on function public._trip_split_members(uuid),
  public._trip_split_names(uuid),
  public.expense_splits_feed(uuid),
  public.set_expense_splits(uuid,uuid,jsonb),
  public.record_trip_settlement(uuid,uuid,bigint,text)
  from public, anon;
grant execute on function public.expense_splits_feed(uuid),
  public.set_expense_splits(uuid,uuid,jsonb),
  public.record_trip_settlement(uuid,uuid,bigint,text)
  to authenticated;

commit;
