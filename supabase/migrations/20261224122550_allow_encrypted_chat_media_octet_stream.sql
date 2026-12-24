begin;

update storage.buckets
set allowed_mime_types = array_append(allowed_mime_types, 'application/octet-stream')
where id = 'hellodev-media'
  and not ('application/octet-stream' = any(coalesce(allowed_mime_types, array[]::text[])));

commit;
