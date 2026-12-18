begin;

create table public.trip_commitments (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid references public.trips(id) on delete set null,
  traveller uuid not null references auth.users(id) on delete cascade,
  host uuid references auth.users(id) on delete set null,
  trip_name text not null,
  starts_on date not null,
  ends_on date not null check (ends_on >= starts_on),
  withdrawn boolean not null default false,
  host_report text check (host_report in ('attended','missed','cancelled')),
  traveller_report text check (traveller_report in ('attended','missed','cancelled')),
  outcome text generated always as (
    case when withdrawn then 'withdrawn'
         when host_report = traveller_report then host_report
         when host_report is not null and traveller_report is not null then 'disputed'
         else 'pending' end
  ) stored,
  unique (trip_id,traveller)
);
create index trip_commitments_by_traveller on public.trip_commitments(traveller, outcome);
create index trip_commitments_by_host on public.trip_commitments(host, ends_on);
alter table public.trip_commitments enable row level security;
revoke all on public.trip_commitments from public, anon, authenticated;

create function public.attendance_today() returns date language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;

create function public.set_trip_commitment(p_trip uuid, p_commit boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare t public.trips%rowtype; caller uuid := auth.uid();
begin
  select * into t from public.trips where id = p_trip for share;
  if caller is null or p_commit is null or t.id is null or t.owner_id = caller then
    raise exception 'Only a joined traveller can change a commitment.';
  end if;
  perform 1 from public.trip_members where trip_id=p_trip and user_id=caller for share;
  if not found or t.start_date is null or t.end_date is null or t.start_date <= public.attendance_today() then
    raise exception 'A commitment needs a joined trip with future dates.';
  end if;
  if p_commit then
    insert into public.trip_commitments(trip_id,traveller,host,trip_name,starts_on,ends_on)
      values (t.id,caller,t.owner_id,t.name,t.start_date,t.end_date)
      on conflict (trip_id,traveller) do update set withdrawn=false, trip_name=excluded.trip_name,
        starts_on=excluded.starts_on, ends_on=excluded.ends_on
        where trip_commitments.withdrawn;
  else
    update public.trip_commitments set withdrawn=true where trip_id=p_trip and traveller=caller
      and starts_on > public.attendance_today();
  end if;
end $$;

create function public.attendance_member_left() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.trip_commitments set withdrawn=true where trip_id=old.trip_id and traveller=old.user_id
    and starts_on > public.attendance_today();
  return old;
end $$;
create trigger attendance_member_left after delete on public.trip_members
for each row execute function public.attendance_member_left();

create function public.attendance_schedule_changed() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    update public.trip_commitments set withdrawn=true where trip_id=old.id and ends_on >= public.attendance_today();
    return old;
  end if;
  if (old.start_date,old.end_date) is distinct from (new.start_date,new.end_date) then
    update public.trip_commitments set withdrawn=true where trip_id=old.id and ends_on >= public.attendance_today();
  end if;
  return new;
end $$;
create trigger attendance_schedule_changed before update of start_date,end_date or delete on public.trips
for each row execute function public.attendance_schedule_changed();

create function public.report_trip_attendance(p_id uuid, p_report text)
returns void language plpgsql security definer set search_path = '' as $$
declare c public.trip_commitments%rowtype; caller uuid := auth.uid();
begin
  select * into c from public.trip_commitments where id=p_id and caller in (host,traveller) for update;
  if not found or c.withdrawn or c.ends_on >= public.attendance_today() or p_report is null
     or p_report not in ('attended','missed','cancelled') then
    raise exception 'Attendance cannot be reported for this commitment.';
  end if;
  if c.outcome in ('attended','missed','cancelled') then
    if c.outcome=p_report then return; end if;
    raise exception 'Both people already confirmed this outcome.';
  end if;
  update public.trip_commitments set
    host_report=case when caller=host then p_report else host_report end,
    traveller_report=case when caller=traveller then p_report else traveller_report end where id=c.id;
end $$;

create function public.my_trip_attendance() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',c.id,'name',c.trip_name,'start',c.starts_on,'end',c.ends_on,
    'as_host',c.host is not distinct from auth.uid(),'person',coalesce(nullif(split_part(trim(u.raw_user_meta_data->>'full_name'),' ',1),''),'Traveller'),
    'outcome',c.outcome,'host_report',c.host_report,'traveller_report',c.traveller_report,
    'can_report',c.host is not null and c.ends_on < public.attendance_today() and c.outcome in ('pending','disputed')
  ) order by c.ends_on desc,c.trip_name,c.id),'[]'::jsonb)
  from public.trip_commitments c join auth.users u on u.id=c.traveller
  where auth.uid() in (c.traveller,c.host)
$$;

create function public.group_trip_attendance(p_trip uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'is_host', t.owner_id=auth.uid(),
    'can_change', t.owner_id<>auth.uid() and t.start_date > public.attendance_today()
      and t.end_date is not null and (me.id is null or me.withdrawn or me.starts_on > public.attendance_today()),
    'committed', me.id is not null and not me.withdrawn,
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

revoke all on function public.attendance_today(), public.attendance_schedule_changed(), public.attendance_member_left(),
  public.set_trip_commitment(uuid,boolean), public.report_trip_attendance(uuid,text),
  public.my_trip_attendance(), public.group_trip_attendance(uuid) from public,anon,authenticated;
grant execute on function public.set_trip_commitment(uuid,boolean), public.report_trip_attendance(uuid,text),
  public.my_trip_attendance(), public.group_trip_attendance(uuid) to authenticated;
commit;
