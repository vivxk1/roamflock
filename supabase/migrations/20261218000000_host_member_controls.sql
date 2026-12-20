begin;

-- Removals are trip-specific and visible only through host-checked functions.
create table public.trip_member_removals (
  trip_id uuid not null references public.trips(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  removed_at timestamptz not null default now(),
  primary key (trip_id,user_id)
);
alter table public.trip_member_removals enable row level security;
revoke all on public.trip_member_removals from public,anon,authenticated;

create function public.host_trip_members(p_trip uuid)
returns table(user_id uuid,name text,removed boolean)
language plpgsql stable security definer set search_path='' as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.trips where id=p_trip and owner_id=auth.uid()
  ) then
    raise exception 'Only the trip host can manage members.' using errcode='42501';
  end if;
  return query
    select u.id,
      coalesce(nullif(split_part(trim(u.raw_user_meta_data->>'full_name'),' ',1),''),'Traveller'),
      r.user_id is not null
    from auth.users u
    left join public.trip_members m on m.user_id=u.id and m.trip_id=p_trip
    left join public.trip_member_removals r on r.user_id=u.id and r.trip_id=p_trip
    where m.user_id is not null or r.user_id is not null
    order by (r.user_id is not null),coalesce(m.joined_at,r.removed_at),u.id;
end $$;

create function public.set_trip_member_removed(p_trip uuid,p_person uuid,p_removed boolean)
returns void language plpgsql security definer set search_path='' as $$
declare host uuid;
begin
  -- Use the same lock as joining and changing capacity, so removing and joining
  -- cannot race to restore membership or overfill a trip.
  select owner_id into host from public.trips where id=p_trip for update;
  if auth.uid() is null or host is distinct from auth.uid() then
    raise exception 'Only the trip host can manage members.' using errcode='42501';
  end if;
  if p_person is null or p_person=host or p_removed is null then
    raise exception 'Choose a guest to manage.' using errcode='P0001';
  end if;
  if p_removed then
    if not exists(select 1 from public.trip_members where trip_id=p_trip and user_id=p_person)
       and not exists(select 1 from public.trip_member_removals where trip_id=p_trip and user_id=p_person) then
      raise exception 'This traveller is no longer a member. Refresh the list.' using errcode='P0001';
    end if;
    insert into public.trip_member_removals(trip_id,user_id) values(p_trip,p_person)
      on conflict(trip_id,user_id) do nothing;
    -- Existing attendance trigger withdraws future commitments. Past attendance
    -- remains intact and is never changed into a no-show by this action.
    delete from public.trip_members where trip_id=p_trip and user_id=p_person;
  else
    delete from public.trip_member_removals where trip_id=p_trip and user_id=p_person;
    -- Permission to join again does not automatically restore membership.
  end if;
end $$;

create or replace function public.set_trip_membership(p_trip uuid,p_join boolean)
returns void language plpgsql security definer set search_path='' as $$
declare caller uuid:=auth.uid(); host uuid; accepting boolean; capacity integer;
begin
  if caller is null or p_join is null then
    raise exception 'Sign in to change trip membership.' using errcode='42501';
  end if;
  select owner_id,is_public,guest_limit into host,accepting,capacity
    from public.trips where id=p_trip for update;
  if not p_join then
    delete from public.trip_members where trip_id=p_trip and user_id=caller;
    return;
  end if;
  if exists(select 1 from public.trip_member_removals where trip_id=p_trip and user_id=caller) then
    raise exception 'The host has removed you from this trip. You cannot rejoin unless the host allows it.' using errcode='P0001';
  end if;
  if exists(select 1 from public.trip_members where trip_id=p_trip and user_id=caller) then return; end if;
  if host is null or not accepting or host=caller then
    raise exception 'This trip cannot be joined.' using errcode='P0001';
  end if;
  if capacity is not null and (select count(*) from public.trip_members where trip_id=p_trip)>=capacity then
    raise exception 'This trip is full.' using errcode='P0001';
  end if;
  insert into public.trip_members(trip_id,user_id) values(p_trip,caller)
    on conflict(trip_id,user_id) do nothing;
end $$;

revoke all on function public.host_trip_members(uuid),
  public.set_trip_member_removed(uuid,uuid,boolean),public.set_trip_membership(uuid,boolean) from public,anon;
grant execute on function public.host_trip_members(uuid),
  public.set_trip_member_removed(uuid,uuid,boolean),public.set_trip_membership(uuid,boolean) to authenticated;
commit;
