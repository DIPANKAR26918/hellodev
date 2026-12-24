-- Normalize paths returned by the Storage upload API before they are
-- passed back to Bucket APIs. The bucket name is not part of an object name.
begin;

update public.post_media
set storage_path = substring(
  storage_path from length('hellodev-media/') + 1
)
where storage_path like 'hellodev-media/%';

update public.stories
set storage_path = substring(
  storage_path from length('hellodev-media/') + 1
)
where storage_path like 'hellodev-media/%';

alter table public.post_media
  drop constraint if exists post_media_storage_path_is_bucket_relative;
alter table public.post_media
  add constraint post_media_storage_path_is_bucket_relative
  check (storage_path not like 'hellodev-media/%');

alter table public.stories
  drop constraint if exists stories_storage_path_is_bucket_relative;
alter table public.stories
  add constraint stories_storage_path_is_bucket_relative
  check (storage_path not like 'hellodev-media/%');

commit;
