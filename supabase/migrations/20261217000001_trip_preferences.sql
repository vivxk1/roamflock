begin;

alter table public.trips
  add column if not exists starting_city text check (char_length(starting_city) between 1 and 100),
  add column if not exists travel_style text check (travel_style in ('relaxed','adventure','sightseeing','mixed')),
  add column if not exists expected_min_paise bigint,
  add column if not exists expected_max_paise bigint;
alter table public.trips drop constraint if exists trips_expected_cost_range;
alter table public.trips add constraint trips_expected_cost_range check (
  (expected_min_paise is null and expected_max_paise is null) or
  (expected_min_paise is not null and expected_max_paise is not null
    and expected_min_paise >= 0 and expected_max_paise >= expected_min_paise
    and expected_max_paise <= 99999999999)
);
grant insert (starting_city,travel_style,expected_min_paise,expected_max_paise),
  update (starting_city,travel_style,expected_min_paise,expected_max_paise) on public.trips to authenticated;

drop function public.community_trip_feed(boolean,text,integer);
create function public.community_trip_feed(p_joined boolean, p_search text, p_offset integer)
returns table (
  id uuid, name text, destination text, start_date date, end_date date,
  is_public boolean, is_host boolean, joined boolean, people bigint, host_name text, guest_limit integer, guest_count bigint, starting_city text, travel_style text, expected_min_paise bigint, expected_max_paise bigint
)
language sql stable security definer set search_path = '' as $$
  select t.id, t.name, t.destination, t.start_date, t.end_date, t.is_public,
         t.owner_id = auth.uid(), me.user_id is not null,
         1 + (select count(*) from public.trip_members m where m.trip_id = t.id),
         coalesce(nullif(split_part(trim(u.raw_user_meta_data->>'full_name'), ' ', 1), ''), 'Traveller'),
         t.guest_limit, (select count(*) from public.trip_members m where m.trip_id=t.id),
         t.starting_city,t.travel_style,t.expected_min_paise,t.expected_max_paise
  from public.trips t join auth.users u on u.id = t.owner_id
  left join public.trip_members me on me.trip_id = t.id and me.user_id = auth.uid()
  where auth.uid() is not null
    and (case when p_joined then me.user_id is not null else t.is_public end)
    and strpos(lower(t.name || ' ' || t.destination), lower(trim(coalesce(p_search, '')))) > 0
  order by t.created_at desc, t.id desc
  limit 21 offset greatest(coalesce(p_offset, 0), 0)
$$;

create or replace function public.community_trip_group(p_trip uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'guest_limit',t.guest_limit,'guest_count',(select count(*) from public.trip_members m where m.trip_id=t.id),
    'starting_city',t.starting_city,'travel_style',t.travel_style,
    'expected_min_paise',t.expected_min_paise,'expected_max_paise',t.expected_max_paise,
    'name', t.name, 'destination', t.destination, 'start_date', t.start_date, 'end_date', t.end_date,
    'people', (select jsonb_agg(jsonb_build_object(
      'name', coalesce(nullif(split_part(trim(u.raw_user_meta_data->>'full_name'), ' ', 1), ''), 'Traveller'),
      'host', r.host
    ) order by r.host desc, r.since, r.person)
      from (select t.owner_id as person, true as host, t.created_at as since
            union all select m.user_id, false, m.joined_at from public.trip_members m where m.trip_id = t.id) r
      join auth.users u on u.id = r.person),
    'activities', coalesce((select jsonb_agg(jsonb_build_object('name', a.name, 'activity_date', a.activity_date)
      order by a.activity_date, a.created_at, a.id)
      from public.trip_activities a where a.trip_id = t.id), '[]'::jsonb)
  ) from public.trips t
  where t.id = p_trip and auth.uid() is not null and
    (t.owner_id = auth.uid() or exists (select 1 from public.trip_members m
      where m.trip_id = t.id and m.user_id = auth.uid()))
$$;



create or replace function public.community_trip_preview(p_trip uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'guest_limit',t.guest_limit,'guest_count',(select count(*) from public.trip_members m where m.trip_id=t.id),
    'starting_city',t.starting_city,'travel_style',t.travel_style,
    'expected_min_paise',t.expected_min_paise,'expected_max_paise',t.expected_max_paise,
    'name', t.name, 'destination', t.destination,
    'start_date', t.start_date, 'end_date', t.end_date,
    'host_name', coalesce(nullif(split_part(trim(u.raw_user_meta_data->>'full_name'), ' ', 1), ''), 'Traveller'),
    'activities', coalesce((
      select jsonb_agg(jsonb_build_object('name', a.name, 'activity_date', a.activity_date)
        order by a.activity_date, a.created_at, a.id)
      from public.trip_activities a where a.trip_id = t.id
    ), '[]'::jsonb)
  ) from public.trips t join auth.users u on u.id = t.owner_id
  where t.id = p_trip and t.is_public and auth.uid() is not null
$$;



revoke all on function public.community_trip_feed(boolean,text,integer),public.community_trip_group(uuid),
  public.community_trip_preview(uuid) from public,anon;
grant execute on function public.community_trip_feed(boolean,text,integer),public.community_trip_group(uuid),
  public.community_trip_preview(uuid) to authenticated;

commit;
