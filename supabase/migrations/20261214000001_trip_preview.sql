begin;

create or replace function public.community_trip_preview(p_trip uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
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

revoke all on function public.community_trip_preview(uuid) from public, anon;
grant execute on function public.community_trip_preview(uuid) to authenticated;

commit;
