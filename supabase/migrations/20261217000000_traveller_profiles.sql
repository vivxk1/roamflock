begin;

create table if not exists public.traveller_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  bio text not null default '' check (char_length(bio)<=500),
  city text not null default '' check (char_length(city)<=100),
  interests text not null default '' check (char_length(interests)<=200)
);
alter table public.traveller_profiles enable row level security;
revoke all on public.traveller_profiles from public,anon,authenticated;

create schema if not exists roamflock_private;
create or replace function roamflock_private.shares_trip(p_person uuid, p_trip uuid default null)
returns boolean language sql stable security definer set search_path='' as $$
  select auth.uid() is not null and exists (
    select 1 from public.trips t where (p_trip is null or t.id=p_trip)
      and (t.owner_id=auth.uid() or exists(select 1 from public.trip_members m where m.trip_id=t.id and m.user_id=auth.uid()))
      and (t.owner_id=p_person or exists(select 1 from public.trip_members m where m.trip_id=t.id and m.user_id=p_person))
  )
$$;
revoke all on function roamflock_private.shares_trip(uuid,uuid) from public,anon;
grant usage on schema roamflock_private to authenticated;
grant execute on function roamflock_private.shares_trip(uuid,uuid) to authenticated;

create or replace function public.get_traveller_profile(p_person uuid default null,p_trip uuid default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare person uuid:=coalesce(p_person,auth.uid());
begin
  if auth.uid() is null or (person<>auth.uid() and
      (p_trip is null or not roamflock_private.shares_trip(person,p_trip))) then
    raise exception 'Profiles are shared with current trip members.' using errcode='42501';
  end if;
  return (select jsonb_build_object(
    'id',u.id,'name',coalesce(nullif(split_part(trim(u.raw_user_meta_data->>'full_name'),' ',1),''),'Traveller'),
    'editable',person=auth.uid(),'bio',coalesce(p.bio,''),'city',coalesce(p.city,''),'interests',coalesce(p.interests,''),
    'attended',(select count(*) from public.trip_commitments c where c.traveller=person and c.outcome='attended'),
    'missed',(select count(*) from public.trip_commitments c where c.traveller=person and c.outcome='missed')
  ) from auth.users u left join public.traveller_profiles p on p.user_id=u.id where u.id=person);
end $$;

create or replace function public.save_traveller_profile(p_bio text,p_city text,p_interests text)
returns void language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null then raise exception 'Sign in to save your profile.' using errcode='42501'; end if;
  insert into public.traveller_profiles(user_id,bio,city,interests)
  values(auth.uid(),btrim(coalesce(p_bio,'')),btrim(coalesce(p_city,'')),btrim(coalesce(p_interests,'')))
  on conflict(user_id) do update set bio=excluded.bio,city=excluded.city,interests=excluded.interests;
end $$;
revoke all on function public.get_traveller_profile(uuid,uuid),public.save_traveller_profile(text,text,text) from public,anon;
grant execute on function public.get_traveller_profile(uuid,uuid),public.save_traveller_profile(text,text,text) to authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('traveller-photos','traveller-photos',false,8388608,array['image/jpeg','image/png','image/webp'])
on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

create or replace function roamflock_private.can_read_traveller_photo(object_name text)
returns boolean language sql stable security definer set search_path='' as $$
  select case when object_name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/profile$'
    then split_part(object_name,'/',1)::uuid=auth.uid()
      or roamflock_private.shares_trip(split_part(object_name,'/',1)::uuid)
    else false end
$$;
revoke all on function roamflock_private.can_read_traveller_photo(text) from public,anon;
grant execute on function roamflock_private.can_read_traveller_photo(text) to authenticated;
drop policy if exists traveller_photo_read on storage.objects;
create policy traveller_photo_read on storage.objects for select to authenticated
using(bucket_id='traveller-photos' and roamflock_private.can_read_traveller_photo(name));
drop policy if exists traveller_photo_add on storage.objects;
create policy traveller_photo_add on storage.objects for insert to authenticated
with check(bucket_id='traveller-photos' and name=auth.uid()::text||'/profile');
drop policy if exists traveller_photo_replace on storage.objects;
create policy traveller_photo_replace on storage.objects for update to authenticated
using(bucket_id='traveller-photos' and name=auth.uid()::text||'/profile')
with check(bucket_id='traveller-photos' and name=auth.uid()::text||'/profile');



create or replace function public.group_trip_attendance(p_trip uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'is_host', t.owner_id=auth.uid(),
    'can_change', t.owner_id<>auth.uid() and t.start_date > public.attendance_today()
      and t.end_date is not null and (me.id is null or me.withdrawn or me.starts_on > public.attendance_today()),
    'committed', me.id is not null and not me.withdrawn,
    'committed_count', (
      select count(*) from public.trip_members m
      join public.trip_commitments c on c.trip_id=m.trip_id and c.traveller=m.user_id
      where m.trip_id=t.id and not c.withdrawn
        and c.starts_on=t.start_date and c.ends_on=t.end_date
    ),
    'people', (select jsonb_agg(jsonb_build_object(
       'id',r.person,'name',coalesce(nullif(split_part(trim(u.raw_user_meta_data->>'full_name'),' ',1),''),'Traveller'),
       'host',r.is_host,'attended',s.attended,'missed',s.missed
    ) order by r.is_host desc,r.since,r.person) from (
      select t.owner_id as person,true as is_host,t.created_at as since union all
      select m.user_id,false,m.joined_at from public.trip_members m where m.trip_id=t.id
    ) r join auth.users u on u.id=r.person cross join lateral (
      select count(*) filter(where c.outcome='attended') attended,count(*) filter(where c.outcome='missed') missed
      from public.trip_commitments c where c.traveller=r.person
    ) s)
  ) from public.trips t left join public.trip_commitments me on me.trip_id=t.id and me.traveller=auth.uid()
  where t.id=p_trip and (t.owner_id=auth.uid() or exists
    (select 1 from public.trip_members m where m.trip_id=t.id and m.user_id=auth.uid()))
$$;


revoke all on function public.group_trip_attendance(uuid) from public,anon;
grant execute on function public.group_trip_attendance(uuid) to authenticated;
commit;
