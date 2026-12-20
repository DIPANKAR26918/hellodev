-- Codeforces permits at most one public API call every two seconds.
-- Reserve slots in Postgres so concurrent Edge Function instances share one
-- global throttle instead of racing each other.
create table if not exists public.developer_platform_api_rate_limits (
  provider text primary key check (provider = 'codeforces'),
  next_allowed_at timestamptz not null default now()
);

alter table public.developer_platform_api_rate_limits enable row level security;
revoke all on public.developer_platform_api_rate_limits from public, anon, authenticated;
grant select, insert, update, delete
  on public.developer_platform_api_rate_limits to service_role;

create or replace function public.reserve_developer_platform_api_slot(
  p_provider text,
  p_interval_milliseconds integer default 2200
)
returns timestamptz
language plpgsql
volatile
security definer
set search_path = ''
as $function$
declare
  reserved_at timestamptz;
begin
  if p_provider is distinct from 'codeforces'
    or p_interval_milliseconds is null
    or p_interval_milliseconds not between 2000 and 10000 then
    raise exception using
      errcode = '22023',
      message = 'Unsupported API provider or rate limit interval.';
  end if;

  insert into public.developer_platform_api_rate_limits(provider, next_allowed_at)
  values (p_provider, pg_catalog.clock_timestamp())
  on conflict (provider) do nothing;

  select next_allowed_at
    into reserved_at
    from public.developer_platform_api_rate_limits
    where provider = p_provider
    for update;

  if reserved_at < pg_catalog.clock_timestamp() then
    reserved_at := pg_catalog.clock_timestamp();
  end if;

  update public.developer_platform_api_rate_limits
    set next_allowed_at = reserved_at +
      pg_catalog.make_interval(secs => p_interval_milliseconds / 1000.0)
    where provider = p_provider;

  return reserved_at;
end;
$function$;

revoke all on function public.reserve_developer_platform_api_slot(text, integer)
  from public, anon, authenticated;
grant execute on function public.reserve_developer_platform_api_slot(text, integer)
  to service_role;
