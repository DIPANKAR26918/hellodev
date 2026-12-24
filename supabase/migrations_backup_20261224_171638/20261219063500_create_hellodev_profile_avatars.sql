-- Public avatar objects are separate from the private post/story media bucket.
-- Read access is public so profile photos can be rendered in feeds and public profiles.
-- Writes remain restricted to the authenticated user's own folder.
begin;

insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'hellodev-avatars',
  'hellodev-avatars',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp', 'image/heic']::text[]
)
on conflict (id) do update
set
  name = excluded.name,
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Users can read their own HelloDev avatars" on storage.objects;
create policy "Users can read their own HelloDev avatars"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'hellodev-avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "Users can upload their own HelloDev avatars" on storage.objects;
create policy "Users can upload their own HelloDev avatars"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'hellodev-avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "Users can update their own HelloDev avatars" on storage.objects;
create policy "Users can update their own HelloDev avatars"
  on storage.objects
  for update
  to authenticated
  using (
    bucket_id = 'hellodev-avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'hellodev-avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "Users can delete their own HelloDev avatars" on storage.objects;
create policy "Users can delete their own HelloDev avatars"
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'hellodev-avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

commit;
