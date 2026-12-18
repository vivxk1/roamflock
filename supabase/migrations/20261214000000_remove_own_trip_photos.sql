begin;

create or replace function public.my_owned_trip_photos(p_paths text[])
returns setof text language sql stable security invoker set search_path = '' as $$
  select o.name from storage.objects o
  where o.bucket_id = 'trip-photos'
    and o.name = any(p_paths)
    and o.owner_id = (select auth.uid()::text)
    and roamflock_private.can_access_album(o.name)
$$;
revoke all on function public.my_owned_trip_photos(text[]) from public, anon;
grant execute on function public.my_owned_trip_photos(text[]) to authenticated;

drop policy if exists trip_photo_remove_own on storage.objects;
create policy trip_photo_remove_own on storage.objects for delete to authenticated
using (
  bucket_id = 'trip-photos'
  and owner_id = (select auth.uid()::text)
  and roamflock_private.can_access_album(name)
);

commit;
