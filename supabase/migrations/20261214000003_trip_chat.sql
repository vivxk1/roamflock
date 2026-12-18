begin;

create table if not exists public.trip_chat_messages (
  id bigint generated always as identity primary key,
  trip_id uuid not null references public.trips(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  request_id uuid not null,
  body text not null check (char_length(body) between 1 and 1000 and body ~ '[^[:space:]]'),
  sent_at timestamptz not null default now(),
  unique (trip_id, sender_id, request_id)
);
create index if not exists trip_chat_by_trip on public.trip_chat_messages(trip_id, id desc);
alter table public.trip_chat_messages enable row level security;
revoke all on public.trip_chat_messages from public, anon, authenticated;

create schema if not exists roamflock_private;
create or replace function roamflock_private.require_trip_chat_member(p_trip uuid)
returns void language plpgsql stable set search_path = '' as $$
begin
  if not exists(select 1 from public.trips where id=p_trip and owner_id=auth.uid())
     and not exists(select 1 from public.trip_members where trip_id=p_trip and user_id=auth.uid()) then
    raise exception 'This chat is available to current trip members.' using errcode='42501';
  end if;
end $$;
revoke all on function roamflock_private.require_trip_chat_member(uuid) from public, anon, authenticated;

create or replace function public.trip_chat_page(p_trip uuid, p_before bigint default null)
returns table (id bigint, sender_name text, mine boolean, body text, sent_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform roamflock_private.require_trip_chat_member(p_trip);
  return query select m.id,
    coalesce(nullif(split_part(trim(u.raw_user_meta_data->>'full_name'),' ',1),''),'Traveller'),
    m.sender_id=auth.uid(), m.body,m.sent_at
  from public.trip_chat_messages m join auth.users u on u.id=m.sender_id
  where m.trip_id=p_trip and (p_before is null or m.id<p_before)
  order by m.id desc limit 41;
end $$;

create or replace function public.send_trip_chat_message(p_trip uuid, p_request uuid, p_body text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform roamflock_private.require_trip_chat_member(p_trip);
  insert into public.trip_chat_messages(trip_id,sender_id,request_id,body)
  values(p_trip,auth.uid(),p_request,btrim(p_body))
  on conflict (trip_id,sender_id,request_id) do nothing;
end $$;

revoke all on function public.trip_chat_page(uuid,bigint),public.send_trip_chat_message(uuid,uuid,text) from public,anon;
grant execute on function public.trip_chat_page(uuid,bigint),public.send_trip_chat_message(uuid,uuid,text) to authenticated;
commit;
