begin;

-- Return host status alongside polls so the host can create the first poll.
create or replace function public.trip_polls_feed(p_trip uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'is_host', t.owner_id = auth.uid(),
    'polls', coalesce((
      select jsonb_agg(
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
      )
      from public.trip_polls p
      where p.trip_id = p_trip
    ), '[]'::jsonb)
  )
  from public.trips t
  where t.id = p_trip and public._can_access_trip_group(p_trip);
$$;

commit;
