begin;

alter table public.trips add column if not exists guest_limit integer check (guest_limit > 0);
grant insert (guest_limit), update (guest_limit) on public.trips to authenticated;

create or replace function public.validate_trip_guest_limit()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  if new.guest_limit is not null and new.guest_limit < (select count(*) from public.trip_members where trip_id=new.id) then
    raise exception 'Guest limit cannot be lower than the number already joined.' using errcode='P0001';
  end if;
  return new;
end $$;
revoke all on function public.validate_trip_guest_limit() from public,anon,authenticated;
drop trigger if exists validate_trip_guest_limit on public.trips;
create trigger validate_trip_guest_limit before update of guest_limit on public.trips
for each row execute function public.validate_trip_guest_limit();

drop function public.community_trip_feed(boolean,text,integer);
create function public.community_trip_feed(p_joined boolean, p_search text, p_offset integer)
returns table (
  id uuid, name text, destination text, start_date date, end_date date,
  is_public boolean, is_host boolean, joined boolean, people bigint, host_name text, guest_limit integer, guest_count bigint
)
language sql stable security definer set search_path = '' as $$
  select t.id, t.name, t.destination, t.start_date, t.end_date, t.is_public,
         t.owner_id = auth.uid(), me.user_id is not null,
         1 + (select count(*) from public.trip_members m where m.trip_id = t.id),
         coalesce(nullif(split_part(trim(u.raw_user_meta_data->>'full_name'), ' ', 1), ''), 'Traveller'),
         t.guest_limit, (select count(*) from public.trip_members m where m.trip_id=t.id)
  from public.trips t join auth.users u on u.id = t.owner_id
  left join public.trip_members me on me.trip_id = t.id and me.user_id = auth.uid()
  where auth.uid() is not null
    and (case when p_joined then me.user_id is not null else t.is_public end)
    and strpos(lower(t.name || ' ' || t.destination), lower(trim(coalesce(p_search, '')))) > 0
  order by t.created_at desc, t.id desc
  limit 21 offset greatest(coalesce(p_offset, 0), 0)
$$;

create or replace function public.set_trip_membership(p_trip uuid, p_join boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  host uuid;
  accepting boolean;
  capacity integer;
begin
  if caller is null or p_join is null then
    raise exception 'Sign in to change trip membership.';
  end if;
  if not p_join then
    delete from public.trip_members where trip_id = p_trip and user_id = caller;
    return;
  end if;
  select owner_id, is_public, guest_limit into host, accepting, capacity from public.trips
    where id = p_trip for update;
  if exists (select 1 from public.trip_members where trip_id = p_trip and user_id = caller) then
    return;
  end if;
  if host is null or not accepting or host = caller then
    raise exception 'This trip cannot be joined.';
  end if;
  if capacity is not null and (select count(*) from public.trip_members where trip_id=p_trip) >= capacity then
    raise exception 'This trip is full.' using errcode='P0001';
  end if;
  insert into public.trip_members(trip_id, user_id) values (p_trip, caller)
    on conflict (trip_id, user_id) do nothing;
end
$$;

create or replace function public.community_trip_group(p_trip uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'guest_limit',t.guest_limit,'guest_count',(select count(*) from public.trip_members m where m.trip_id=t.id),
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


revoke all on function public.community_trip_feed(boolean,text,integer),public.set_trip_membership(uuid,boolean),
  public.community_trip_group(uuid),public.community_trip_preview(uuid) from public,anon;
grant execute on function public.community_trip_feed(boolean,text,integer),public.set_trip_membership(uuid,boolean),
  public.community_trip_group(uuid),public.community_trip_preview(uuid) to authenticated;

commit;
