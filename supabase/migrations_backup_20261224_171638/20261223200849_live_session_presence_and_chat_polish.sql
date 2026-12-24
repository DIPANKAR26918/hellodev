begin;

-- Presence is a live heartbeat, not a lifetime join record. Cards count only
-- members whose room connection has refreshed this timestamp recently.
alter table public.developer_session_participants
  add column if not exists last_seen_at timestamptz not null default now();

create index if not exists developer_session_participants_live_presence_idx
  on public.developer_session_participants(session_id, last_seen_at desc);

create or replace function public.touch_developer_session_presence(
  p_session_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'Sign in to update live-room presence.'
      using errcode = '42501';
  end if;

  if not exists (
    select 1
    from public.developer_sessions s
    where s.id = p_session_id
      and s.status = 'live'
  ) then
    raise exception 'This live session has ended.'
      using errcode = 'P0002';
  end if;

  update public.developer_session_participants
  set last_seen_at = now()
  where session_id = p_session_id
    and user_id = v_user_id;

  if not found then
    raise exception 'Join the live session before updating presence.'
      using errcode = '42501';
  end if;
end;
$function$;

revoke all on function public.touch_developer_session_presence(uuid)
  from public, anon;
grant execute on function public.touch_developer_session_presence(uuid)
  to authenticated;

comment on column public.developer_session_participants.last_seen_at is
  'Last live-room heartbeat. Cards count viewers active within the last 90 seconds.';

commit;
