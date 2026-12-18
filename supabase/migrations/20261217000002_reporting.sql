begin;

create schema if not exists roamflock_private;
create table if not exists roamflock_private.report_reviewers (
  user_id uuid primary key references auth.users(id) on delete cascade
);
revoke all on roamflock_private.report_reviewers from public,anon,authenticated;

create table if not exists public.community_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid references auth.users(id) on delete set null,
  request_id uuid not null,
  trip_id uuid references public.trips(id) on delete set null,
  subject_user uuid references auth.users(id) on delete set null,
  kind text not null check(kind in ('traveller','message','photo')),
  target text not null,
  category text not null check(category in ('harassment','spam','privacy','safety','other')),
  details text not null check(char_length(details)<=1000),
  snapshot jsonb not null,
  created_at timestamptz not null default now(),
  status text not null default 'open' check(status in ('open','resolved','dismissed')),
  review_note text not null default '' check(char_length(review_note)<=1000),
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  unique(reporter_id,request_id)
);
create index if not exists community_reports_review_queue on public.community_reports(status,created_at desc,id desc);
alter table public.community_reports enable row level security;
revoke all on public.community_reports from public,anon,authenticated;

create or replace function public.can_review_reports()
returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from roamflock_private.report_reviewers where user_id=auth.uid())
$$;

create or replace function public.submit_community_report(
  p_request uuid,p_trip uuid,p_kind text,p_target text,p_category text,p_details text)
returns void language plpgsql security definer set search_path='' as $$
declare subject uuid; evidence jsonb; trip_name text;
begin
  if auth.uid() is null or p_trip is null or not roamflock_private.shares_trip(auth.uid(),p_trip) then
    raise exception 'Reports can be submitted by current trip members.' using errcode='42501';
  end if;
  select name into trip_name from public.trips where id=p_trip;
  if p_kind='traveller' then
    subject=p_target::uuid;
    if not roamflock_private.shares_trip(subject,p_trip) then
      raise exception 'This traveller is unavailable.' using errcode='42501';
    end if;
    evidence=(public.get_traveller_profile(subject,p_trip)-'editable'-'attended'-'missed')||jsonb_build_object('profile_photo',subject::text||'/profile');
  elsif p_kind='message' then
    select sender_id,jsonb_build_object('body',body,'sent_at',sent_at)
      into subject,evidence from public.trip_chat_messages where id=p_target::bigint and trip_id=p_trip;
  elsif p_kind='photo' then
    if split_part(p_target,'/',1)<>p_trip::text then
      raise exception 'This photo is unavailable.' using errcode='42501';
    end if;
    select nullif(owner_id,'')::uuid,jsonb_build_object('path',name)
      into subject,evidence from storage.objects where bucket_id='trip-photos' and name=p_target;
  else
    raise exception 'Choose a report type.';
  end if;
  if evidence is null or subject=auth.uid() then
    raise exception 'This content cannot be reported.' using errcode='42501';
  end if;
  insert into public.community_reports(reporter_id,request_id,trip_id,subject_user,kind,target,category,details,snapshot)
    values(auth.uid(),p_request,p_trip,subject,p_kind,p_target,p_category,btrim(coalesce(p_details,'')),
      evidence||jsonb_build_object('trip_name',trip_name))
    on conflict(reporter_id,request_id) do nothing;
end $$;

create or replace function public.community_report_page(p_status text,p_offset integer default 0)
returns table(id uuid,created_at timestamptz,kind text,category text,details text,snapshot jsonb,
  reporter_id uuid,reporter_name text,subject_user uuid,status text,review_note text)
language plpgsql stable security definer set search_path='' as $$
begin
  if not public.can_review_reports() then
    raise exception 'Reviewer access is required.' using errcode='42501';
  end if;
  return query select r.id,r.created_at,r.kind,r.category,r.details,r.snapshot,r.reporter_id,
    coalesce(nullif(split_part(trim(u.raw_user_meta_data->>'full_name'),' ',1),''),'Traveller'),
    r.subject_user,r.status,r.review_note from public.community_reports r
    left join auth.users u on u.id=r.reporter_id
    where r.status=p_status order by r.created_at desc,r.id desc
    limit 21 offset greatest(coalesce(p_offset,0),0);
end $$;

create or replace function public.review_community_report(p_id uuid,p_status text,p_note text)
returns void language plpgsql security definer set search_path='' as $$
begin
  if not public.can_review_reports() then
    raise exception 'Reviewer access is required.' using errcode='42501';
  end if;
  if p_status not in ('resolved','dismissed') or p_status is null then
    raise exception 'Choose a review outcome.';
  end if;
  update public.community_reports set status=p_status,review_note=btrim(coalesce(p_note,'')),
    reviewed_by=auth.uid(),reviewed_at=now() where id=p_id and status='open';
  if not found then raise exception 'This report has already been reviewed. Refresh the inbox.'; end if;
end $$;

revoke all on function public.can_review_reports(),public.submit_community_report(uuid,uuid,text,text,text,text),
  public.community_report_page(text,integer),public.review_community_report(uuid,text,text) from public,anon;
grant execute on function public.can_review_reports(),public.submit_community_report(uuid,uuid,text,text,text,text),
  public.community_report_page(text,integer),public.review_community_report(uuid,text,text) to authenticated;
create or replace function roamflock_private.can_review_reported_photo(object_name text,photo_bucket text)
returns boolean language sql stable security definer set search_path='' as $$
  select public.can_review_reports() and exists(select 1 from public.community_reports r where
    (photo_bucket='trip-photos' and r.kind='photo' and r.target=object_name)
    or (photo_bucket='traveller-photos' and r.kind='traveller' and r.target||'/profile'=object_name))
$$;
revoke all on function roamflock_private.can_review_reported_photo(text,text) from public,anon;
grant execute on function roamflock_private.can_review_reported_photo(text,text) to authenticated;
drop policy if exists report_reviewer_photo on storage.objects;
create policy report_reviewer_photo on storage.objects for select to authenticated
using(bucket_id in ('trip-photos','traveller-photos') and roamflock_private.can_review_reported_photo(name,bucket_id));

do $$
declare reviewer uuid;
begin
  select id into reviewer from auth.users where lower(email)='keshawarai@gmail.com';
  if reviewer is null then
    raise exception 'The reviewer account keshawarai@gmail.com must be registered first.';
  end if;
  insert into roamflock_private.report_reviewers(user_id) values(reviewer) on conflict do nothing;
end $$;

commit;
