select cron.schedule(
  'hellodev-expire-nearby-developer-locations',
  '*/15 * * * *',
  $job$
    delete from public.developer_location_presence
    where expires_at <= now();
  $job$
);