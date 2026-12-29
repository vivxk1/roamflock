begin;

-- Group polls let the host ask the group to decide on activities or dates.
-- All reads and writes go through membership-checked security-definer RPCs.
create table public.trip_polls (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references public.trips(id) on delete cascade,
  created_by uuid not null references auth.users(id) on delete cascade,
  question text not null check (length(trim(question)) between 1 and 160),
  closed boolean not null default false,
  created_at timestamptz not null default now()
);
create index trip_polls_by_trip on public.trip_polls (trip_id, created_at, id);

create table public.trip_poll_options (
  id uuid primary key default gen_random_uuid(),
  poll_id uuid not null references public.trip_polls(id) on delete cascade,
  label text not null check (length(trim(label)) between 1 and 120),
  position smallint not null,
  unique (poll_id, label)
);
create index trip_poll_options_by_poll on public.trip_poll_options (poll_id, position, id);

create table public.trip_poll_votes (
  poll_id uuid not null references public.trip_polls(id) on delete cascade,
  option_id uuid not null references public.trip_poll_options(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (poll_id, user_id)
);
create index trip_poll_votes_by_option on public.trip_poll_votes (option_id);

alter table public.trip_polls enable row level security;
alter table public.trip_poll_options enable row level security;
alter table public.trip_poll_votes enable row level security;
revoke all on public.trip_polls, public.trip_poll_options,
  public.trip_poll_votes from public, anon, authenticated;

-- Hosts and current guests may participate; removed guests may not.
create function public._can_access_trip_group(p_trip uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and exists (
    select 1 from public.trips t
    where t.id = p_trip
      and not exists (
        select 1 from public.trip_member_removals r
        where r.trip_id = t.id and r.user_id = auth.uid()
      )
      and (
        t.owner_id = auth.uid()
        or exists (
          select 1 from public.trip_members m
          where m.trip_id = t.id and m.user_id = auth.uid()
        )
      )
  );
$$;

create function public.trip_polls_feed(p_trip uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', p.id,
      'question', p.question,
      'closed', p.closed,
      'created_at', p.created_at,
      'is_host', t.owner_id = auth.uid(),
      'can_vote', not p.closed and public._can_access_trip_group(p_trip),
      'my_vote', (
        select v.option_id from public.trip_poll_votes v
        where v.poll_id = p.id and v.user_id = auth.uid()
      ),
      'total_votes', (
        select count(*) from public.trip_poll_votes v where v.poll_id = p.id
      ),
      'options', coalesce((
        select jsonb_agg(
          jsonb_build_object(
            'id', o.id,
            'label', o.label,
            'votes', (
              select count(*) from public.trip_poll_votes v
              where v.option_id = o.id
            ),
            'voters', coalesce((
              select jsonb_agg(
                coalesce(
                  nullif(split_part(trim(u.raw_user_meta_data->>'full_name'), ' ', 1), ''),
                  'Traveller'
                ) order by v.created_at, v.user_id
              )
              from public.trip_poll_votes v
              join auth.users u on u.id = v.user_id
              where v.option_id = o.id
            ), '[]'::jsonb)
          ) order by o.position, o.id
        )
        from public.trip_poll_options o where o.poll_id = p.id
      ), '[]'::jsonb)
    ) order by p.created_at desc, p.id desc
  ), '[]'::jsonb)
  from public.trip_polls p
  join public.trips t on t.id = p.trip_id
  where p.trip_id = p_trip and public._can_access_trip_group(p_trip);
$$;

create function public.create_trip_poll(p_trip uuid, p_question text, p_options text[])
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  poll_id uuid;
  cleaned text[] := array[]::text[];
  entry text;
  i integer;
begin
  if auth.uid() is null or not exists (
    select 1 from public.trips where id = p_trip and owner_id = auth.uid()
  ) then
    raise exception 'Only the trip host can create polls.' using errcode='42501';
  end if;
  if p_question is null or length(trim(p_question)) not between 1 and 160 then
    raise exception 'Enter a poll question (1-160 characters).' using errcode='P0001';
  end if;
  if p_options is null or cardinality(p_options) not between 2 and 6 then
    raise exception 'Add between 2 and 6 options.' using errcode='P0001';
  end if;
  for i in 1..cardinality(p_options) loop
    entry := btrim(p_options[i]);
    if entry is null or length(entry) not between 1 and 120 then
      raise exception 'Each option must be 1-120 characters.' using errcode='P0001';
    end if;
    if exists (select 1 from unnest(cleaned) as c where lower(c) = lower(entry)) then
      raise exception 'Poll options must be different.' using errcode='P0001';
    end if;
    cleaned := array_append(cleaned, entry);
  end loop;
  insert into public.trip_polls(trip_id, created_by, question)
    values (p_trip, auth.uid(), btrim(p_question)) returning id into poll_id;
  for i in 1..cardinality(cleaned) loop
    insert into public.trip_poll_options(poll_id, label, position)
      values (poll_id, cleaned[i], i);
  end loop;
  return poll_id;
end $$;

create function public.vote_trip_poll(p_poll uuid, p_option uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  p_trip uuid;
begin
  select p.trip_id into p_trip from public.trip_polls p where p.id = p_poll;
  if p_trip is null or not public._can_access_trip_group(p_trip) then
    raise exception 'This poll is unavailable.' using errcode='42501';
  end if;
  if exists (select 1 from public.trip_polls where id = p_poll and closed) then
    raise exception 'This poll is closed.' using errcode='P0001';
  end if;
  if not exists (
    select 1 from public.trip_poll_options where id = p_option and poll_id = p_poll
  ) then
    raise exception 'Choose an option from this poll.' using errcode='P0001';
  end if;
  insert into public.trip_poll_votes(poll_id, option_id, user_id)
    values (p_poll, p_option, auth.uid())
    on conflict (poll_id, user_id) do update
      set option_id = excluded.option_id, created_at = now();
end $$;

create function public.set_trip_poll_closed(p_poll uuid, p_closed boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or p_closed is null or not exists (
    select 1 from public.trip_polls p
    join public.trips t on t.id = p.trip_id
    where p.id = p_poll and t.owner_id = auth.uid()
  ) then
    raise exception 'Only the trip host can close or reopen polls.' using errcode='42501';
  end if;
  update public.trip_polls set closed = p_closed where id = p_poll;
end $$;

-- A removed guest must not keep a vote in the trip's group polls.
create or replace function public.set_trip_member_removed(p_trip uuid,p_person uuid,p_removed boolean)
returns void language plpgsql security definer set search_path='' as $$
declare host uuid;
begin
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
    delete from public.trip_poll_votes v
      using public.trip_polls p
      where v.poll_id=p.id and p.trip_id=p_trip and v.user_id=p_person;
    delete from public.trip_members where trip_id=p_trip and user_id=p_person;
  else
    delete from public.trip_member_removals where trip_id=p_trip and user_id=p_person;
  end if;
end $$;

revoke all on function public._can_access_trip_group(uuid),
  public.trip_polls_feed(uuid), public.create_trip_poll(uuid,text,text[]),
  public.vote_trip_poll(uuid,uuid), public.set_trip_poll_closed(uuid,boolean)
  from public, anon, authenticated;
grant execute on function public.trip_polls_feed(uuid),
  public.create_trip_poll(uuid,text,text[]),
  public.vote_trip_poll(uuid,uuid), public.set_trip_poll_closed(uuid,boolean)
  to authenticated;

commit;
