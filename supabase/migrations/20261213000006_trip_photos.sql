begin;

insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('trip-photos', 'trip-photos', false, 8388608, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=false, file_size_limit=excluded.file_size_limit,
  allowed_mime_types=excluded.allowed_mime_types;

-- Keep the membership lookup independent of the host-only policies on trips.
create schema if not exists roamflock_private;
create or replace function roamflock_private.can_access_album(object_name text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.trips t
    where t.id = case when split_part(object_name,'/',1) ~
      '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      then split_part(object_name,'/',1)::uuid end
    and (t.owner_id = (select auth.uid()) or exists (
      select 1 from public.trip_members m where m.trip_id=t.id and m.user_id=(select auth.uid())
    ))
  )
$$;
revoke all on function roamflock_private.can_access_album(text) from public,anon;
grant usage on schema roamflock_private to authenticated;
grant execute on function roamflock_private.can_access_album(text) to authenticated;

drop policy if exists trip_photo_read on storage.objects;
create policy trip_photo_read on storage.objects for select to authenticated
using (bucket_id='trip-photos' and roamflock_private.can_access_album(name));

drop policy if exists trip_photo_add on storage.objects;
create policy trip_photo_add on storage.objects for insert to authenticated
with check (bucket_id='trip-photos' and name ~ '^[^/]+/[0-9a-f-]+\.(jpg|png|webp)$'
  and roamflock_private.can_access_album(name));

commit;
