begin;

alter table public.trips add column is_public boolean not null default false;
grant insert (is_public), update (is_public) on public.trips to authenticated;
create index trips_discover_order on public.trips (created_at desc, id desc) where is_public;

create table public.trip_members (
  trip_id uuid not null references public.trips(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (trip_id, user_id)
);
create index trip_members_by_user on public.trip_members (user_id, trip_id);
alter table public.trip_members enable row level security;
revoke all on public.trip_members from public, anon, authenticated;

-- Only the listed fields are shared. Owner-only table policies continue to apply.
create function public.community_trip_feed(p_joined boolean, p_search text, p_offset integer)
returns table (
  id uuid, name text, destination text, start_date date, end_date date,
  is_public boolean, is_host boolean, joined boolean, people bigint, host_name text
)
language sql stable security definer set search_path = '' as $$
  select t.id, t.name, t.destination, t.start_date, t.end_date, t.is_public,
         t.owner_id = auth.uid(), me.user_id is not null,
         1 + (select count(*) from public.trip_members m where m.trip_id = t.id),
         coalesce(nullif(split_part(trim(u.raw_user_meta_data->>'full_name'), ' ', 1), ''), 'Traveller')
  from public.trips t join auth.users u on u.id = t.owner_id
  left join public.trip_members me on me.trip_id = t.id and me.user_id = auth.uid()
  where auth.uid() is not null
    and (case when p_joined then me.user_id is not null else t.is_public end)
    and strpos(lower(t.name || ' ' || t.destination), lower(trim(coalesce(p_search, '')))) > 0
  order by t.created_at desc, t.id desc
  limit 21 offset greatest(coalesce(p_offset, 0), 0)
$$;

create function public.set_trip_membership(p_trip uuid, p_join boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  host uuid;
  accepting boolean;
begin
  if caller is null or p_join is null then
    raise exception 'Sign in to change trip membership.';
  end if;
  if not p_join then
    delete from public.trip_members where trip_id = p_trip and user_id = caller;
    return;
  end if;
  select owner_id, is_public into host, accepting from public.trips
    where id = p_trip for share;
  if exists (select 1 from public.trip_members where trip_id = p_trip and user_id = caller) then
    return;
  end if;
  if host is null or not accepting or host = caller then
    raise exception 'This trip cannot be joined.';
  end if;
  insert into public.trip_members(trip_id, user_id) values (p_trip, caller)
    on conflict (trip_id, user_id) do nothing;
end
$$;

create function public.community_trip_group(p_trip uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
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

revoke all on function public.community_trip_feed(boolean,text,integer),
  public.set_trip_membership(uuid,boolean), public.community_trip_group(uuid) from public, anon;
grant execute on function public.community_trip_feed(boolean,text,integer),
  public.set_trip_membership(uuid,boolean), public.community_trip_group(uuid) to authenticated;

commit;
