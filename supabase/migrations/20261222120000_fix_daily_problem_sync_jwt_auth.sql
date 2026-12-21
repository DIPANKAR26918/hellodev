begin;

-- The Edge Function uses the service_role client to upsert curated
-- problem metadata. service_role bypasses RLS, but still needs SQL table
-- privileges explicitly granted.
grant select, insert, update on public.daily_coding_problems to service_role;

-- The Edge Function now uses Supabase's gateway JWT verification. The
-- service_role JWT must therefore be sent as a Bearer token, not as a
-- function-specific shared header.
create or replace function private.invoke_hellodev_daily_problem_sync()
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_service_role_key text;
begin
  select decrypted_secret into v_service_role_key
  from vault.decrypted_secrets
  where name = 'hellodev_daily_problem_sync_key'
  limit 1;

  if v_service_role_key is null or length(v_service_role_key) < 20 then
    raise warning 'HelloDev daily problem sync skipped: create the hellodev_daily_problem_sync_key Vault secret.';
    return;
  end if;

  perform net.http_post(
    url := 'https://uokgzvzlzzcgvlpfogki.supabase.co/functions/v1/sync-daily-coding-problems',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'apikey', v_service_role_key,
      'Authorization', 'Bearer ' || v_service_role_key
    ),
    body := jsonb_build_object('trigger', 'pg_cron'),
    timeout_milliseconds := 30000
  );
end;
$function$;

revoke all on function private.invoke_hellodev_daily_problem_sync()
  from public, anon, authenticated;

commit;
