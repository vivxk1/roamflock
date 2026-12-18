begin;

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
       'name',coalesce(nullif(split_part(trim(u.raw_user_meta_data->>'full_name'),' ',1),''),'Traveller'),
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

revoke all on function public.group_trip_attendance(uuid) from public, anon;
grant execute on function public.group_trip_attendance(uuid) to authenticated;

commit;
