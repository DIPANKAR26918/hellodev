begin;

alter table public.developer_session_messages
  add column if not exists like_count integer not null default 0,
  add column if not exists is_pinned boolean not null default false,
  add column if not exists pinned_at timestamptz,
  add column if not exists pinned_by uuid references public.profiles(id) on delete set null;

create index if not exists developer_session_messages_pinned_idx
  on public.developer_session_messages(session_id, created_at desc)
  where is_pinned = true;

create table if not exists public.developer_session_message_reactions (
  message_id uuid not null references public.developer_session_messages(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (message_id, user_id)
);
alter table public.developer_session_message_reactions enable row level security;
revoke all on public.developer_session_message_reactions from anon, authenticated;

create or replace function public.toggle_developer_session_message_like(p_message_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_session_id uuid;
  v_reaction_id uuid;
  v_count integer;
  v_rows integer;
  v_liked boolean;
begin
  if auth.uid() is null then
    raise exception 'Sign in to react to a live message.' using errcode = '42501';
  end if;

  select m.session_id into v_session_id
  from public.developer_session_messages m
  join public.developer_sessions s on s.id = m.session_id
  where m.id = p_message_id and s.status = 'live'
  for update of m;

  if v_session_id is null then
    raise exception 'This live message is no longer available.' using errcode = 'P0002';
  end if;
  if not public.is_developer_session_participant(v_session_id) then
    raise exception 'Join the live room before reacting.' using errcode = '42501';
  end if;

  delete from public.developer_session_message_reactions
  where message_id = p_message_id and user_id = auth.uid()
  returning message_id into v_reaction_id;

  if v_reaction_id is not null then
    v_liked := false;
    update public.developer_session_messages
      set like_count = greatest(0, like_count - 1)
    where id = p_message_id
    returning like_count into v_count;
  else
    insert into public.developer_session_message_reactions(message_id, user_id)
    values (p_message_id, auth.uid())
    on conflict (message_id, user_id) do nothing;
    get diagnostics v_rows = row_count;

    if v_rows > 0 then
      v_liked := true;
      update public.developer_session_messages
        set like_count = like_count + 1
      where id = p_message_id
      returning like_count into v_count;
    else
      v_liked := true;
      select like_count into v_count
      from public.developer_session_messages
      where id = p_message_id;
    end if;
  end if;

  return jsonb_build_object('liked', v_liked, 'like_count', coalesce(v_count, 0));
end;
$function$;
revoke all on function public.toggle_developer_session_message_like(uuid)
  from public, anon;
grant execute on function public.toggle_developer_session_message_like(uuid)
  to authenticated;

create or replace function public.get_my_developer_session_message_likes(
  p_session_id uuid
)
returns uuid[]
language sql
stable
security definer
set search_path = ''
as $function$
  select coalesce(
    array_agg(r.message_id),
    array[]::uuid[]
  )
  from public.developer_session_message_reactions r
  join public.developer_session_messages m on m.id = r.message_id
  where m.session_id = p_session_id
    and r.user_id = (select auth.uid())
    and public.is_developer_session_participant(p_session_id);
$function$;

revoke all on function public.get_my_developer_session_message_likes(uuid)
  from public, anon;
grant execute on function public.get_my_developer_session_message_likes(uuid)
  to authenticated;

create or replace function public.set_developer_session_message_pinned(
  p_message_id uuid,
  p_is_pinned boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_session_id uuid;
  v_host_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Sign in to manage live messages.' using errcode = '42501';
  end if;

  select m.session_id, s.host_id into v_session_id, v_host_id
  from public.developer_session_messages m
  join public.developer_sessions s on s.id = m.session_id
  where m.id = p_message_id and s.status = 'live'
  for update of s;

  if v_session_id is null then
    raise exception 'This live message is no longer available.' using errcode = 'P0002';
  end if;
  if v_host_id <> auth.uid() then
    raise exception 'Only the host can pin or unpin live messages.' using errcode = '42501';
  end if;

  if p_is_pinned then
    update public.developer_session_messages
      set is_pinned = false, pinned_at = null, pinned_by = null
    where session_id = v_session_id and is_pinned = true and id <> p_message_id;
  end if;

  update public.developer_session_messages
    set is_pinned = coalesce(p_is_pinned, false),
        pinned_at = case when p_is_pinned then now() else null end,
        pinned_by = case when p_is_pinned then auth.uid() else null end
  where id = p_message_id;
end;
$function$;
revoke all on function public.set_developer_session_message_pinned(uuid, boolean)
  from public, anon;
grant execute on function public.set_developer_session_message_pinned(uuid, boolean)
  to authenticated;

drop policy if exists "Authors can delete their session messages"
  on public.developer_session_messages;
create policy "Authors or hosts can delete session messages"
  on public.developer_session_messages
  for delete to authenticated
  using (
    sender_id = (select auth.uid())
    or exists (
      select 1 from public.developer_sessions s
      where s.id = session_id and s.host_id = (select auth.uid())
    )
  );

-- Supabase Cron is already enabled on the linked production project.
-- Re-running CREATE EXTENSION pg_cron can re-fire Supabase's extension
-- privilege hook and fail when the existing cron grants have dependants.
-- Verify the managed extension instead of trying to install it again.
do $require_existing_cron$
begin
  if not exists (
    select 1
    from pg_catalog.pg_extension
    where extname = 'pg_cron'
  ) then
    raise exception
      'Supabase Cron (pg_cron) is not installed. Enable it from the Supabase Dashboard before applying the HelloDev daily problem scheduler.';
  end if;

  if to_regclass('cron.job') is null then
    raise exception
      'Supabase Cron is installed, but cron.job is missing. Verify the managed Cron installation before applying the HelloDev daily problem scheduler.';
  end if;

  if to_regprocedure('cron.schedule(text,text,text)') is null then
    raise exception
      'Supabase Cron is installed, but cron.schedule(text,text,text) is unavailable. Verify the pg_cron version before applying the HelloDev daily problem scheduler.';
  end if;
end;
$require_existing_cron$;

-- pg_net is available but not yet installed in the linked production project.
create extension if not exists pg_net;
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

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
      'x-hellodev-sync-key', v_service_role_key
    ),
    body := jsonb_build_object('trigger', 'pg_cron'),
    timeout_milliseconds := 30000
  );
end;
$function$;
revoke all on function private.invoke_hellodev_daily_problem_sync()
  from public, anon, authenticated;

do $schedule$
begin
  if not exists (
    select 1 from cron.job where jobname = 'hellodev-daily-problem-sync'
  ) then
    perform cron.schedule(
      'hellodev-daily-problem-sync',
      '5 0 * * *',
      'select private.invoke_hellodev_daily_problem_sync();'
    );
  end if;
end;
$schedule$;

commit;
