begin;

-- Trust & Safety v1: moderation roles, review queue, account restrictions,
-- user-controlled mute/keyword filters, appeals, and database-enforced rules.

create schema if not exists app_private;

-- New accounts start private. Existing accounts retain their current setting.
alter table public.profiles
  alter column is_private set default true,
  add column if not exists allow_comments_from text not null default 'everyone',
  add column if not exists moderation_hidden_at timestamptz,
  add column if not exists moderation_hidden_by uuid references auth.users(id) on delete set null;

alter table public.profiles
  drop constraint if exists profiles_allow_comments_from_allowed;
alter table public.profiles
  add constraint profiles_allow_comments_from_allowed
  check (allow_comments_from in ('everyone', 'followers', 'nobody'));
grant update (allow_comments_from) on table public.profiles to authenticated;

alter table public.posts
  add column if not exists moderation_hidden_at timestamptz,
  add column if not exists moderation_hidden_by uuid references auth.users(id) on delete set null;

alter table public.post_comments
  add column if not exists moderation_hidden_at timestamptz,
  add column if not exists moderation_hidden_by uuid references auth.users(id) on delete set null;

alter table public.stories
  add column if not exists moderation_hidden_at timestamptz,
  add column if not exists moderation_hidden_by uuid references auth.users(id) on delete set null;

alter table public.messages
  add column if not exists moderation_hidden_at timestamptz,
  add column if not exists moderation_hidden_by uuid references auth.users(id) on delete set null;

create table app_private.trust_moderators (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'moderator'
    check (role in ('moderator', 'admin')),
  is_active boolean not null default true,
  granted_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create table app_private.account_restrictions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  scope text not null
    check (scope in ('posting', 'commenting', 'messaging', 'following', 'account')),
  reason_code text not null,
  starts_at timestamptz not null default now(),
  ends_at timestamptz,
  lifted_at timestamptz,
  lifted_by uuid references auth.users(id) on delete set null,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  check (ends_at is null or ends_at > starts_at)
);

create index account_restrictions_active_user_idx
  on app_private.account_restrictions (user_id, scope, ends_at)
  where lifted_at is null;

create table app_private.moderation_audit_log (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid not null references auth.users(id),
  action text not null,
  target_type text not null,
  target_id uuid not null,
  subject_user_id uuid references auth.users(id) on delete set null,
  report_id uuid references public.content_reports(id) on delete set null,
  appeal_id uuid,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index moderation_audit_created_idx
  on app_private.moderation_audit_log (created_at desc);
create index moderation_audit_subject_idx
  on app_private.moderation_audit_log (subject_user_id, created_at desc);

alter table app_private.trust_moderators enable row level security;
alter table app_private.account_restrictions enable row level security;
alter table app_private.moderation_audit_log enable row level security;
revoke all on all tables in schema app_private from public, anon, authenticated;
revoke all on all sequences in schema app_private from public, anon, authenticated;

create table public.user_mutes (
  user_id uuid not null references public.profiles(id) on delete cascade,
  muted_user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, muted_user_id),
  constraint user_mutes_no_self_mute check (user_id <> muted_user_id)
);

create index user_mutes_muted_user_idx
  on public.user_mutes (muted_user_id, user_id);

create table public.muted_keywords (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  keyword text not null,
  created_at timestamptz not null default now(),
  constraint muted_keywords_length check (char_length(keyword) between 2 and 40),
  constraint muted_keywords_normalized check (keyword = lower(btrim(keyword))),
  constraint muted_keywords_no_whitespace check (keyword !~ '\\s')
);

create unique index muted_keywords_user_keyword_idx
  on public.muted_keywords (user_id, keyword);

alter table public.user_mutes enable row level security;
revoke all on table public.user_mutes from anon, authenticated;
grant select, insert, delete on table public.user_mutes to authenticated;

create policy "Users manage their own muted accounts"
  on public.user_mutes for select to authenticated
  using (user_id = (select auth.uid()));
create policy "Users can mute other accounts"
  on public.user_mutes for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and user_id <> muted_user_id
    and exists (select 1 from public.profiles p where p.id = muted_user_id)
  );
create policy "Users can unmute their own muted accounts"
  on public.user_mutes for delete to authenticated
  using (user_id = (select auth.uid()));

alter table public.muted_keywords enable row level security;
revoke all on table public.muted_keywords from anon, authenticated;
grant select, insert, delete on table public.muted_keywords to authenticated;

create policy "Users manage their own muted keywords"
  on public.muted_keywords for select to authenticated
  using (user_id = (select auth.uid()));
create policy "Users can add their own muted keywords"
  on public.muted_keywords for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and char_length(keyword) between 2 and 40
    and keyword = lower(btrim(keyword))
    and keyword !~ '\\s'
  );
create policy "Users can remove their own muted keywords"
  on public.muted_keywords for delete to authenticated
  using (user_id = (select auth.uid()));

create or replace function app_private.is_trust_moderator()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from app_private.trust_moderators m
    where m.user_id = (select auth.uid())
      and m.is_active
  );
$$;

create or replace function app_private.is_current_user_restricted(p_scope text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from app_private.account_restrictions r
    where r.user_id = (select auth.uid())
      and r.scope in (p_scope, 'account')
      and r.lifted_at is null
      and r.starts_at <= now()
      and (r.ends_at is null or r.ends_at > now())
  );
$$;

create or replace function app_private.viewer_muted_author(p_author_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (select auth.uid()) is not null
    and exists (
      select 1
      from public.user_mutes m
      where m.user_id = (select auth.uid())
        and m.muted_user_id = p_author_id
    );
$$;

grant usage on schema app_private to anon, authenticated;
revoke all on function app_private.is_trust_moderator() from public, anon;
revoke all on function app_private.is_current_user_restricted(text) from public, anon;
revoke all on function app_private.viewer_muted_author(uuid) from public, anon;
grant execute on function app_private.is_trust_moderator() to authenticated;
grant execute on function app_private.is_current_user_restricted(text) to authenticated;
grant execute on function app_private.viewer_muted_author(uuid) to anon, authenticated;

create or replace function public.is_trust_moderator()
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select app_private.is_trust_moderator();
$$;
revoke all on function public.is_trust_moderator() from public, anon;
grant execute on function public.is_trust_moderator() to authenticated;

-- Give reporters visibility of their own report state, but keep internal notes
-- and reviewer identity out of the regular client API.
alter table public.content_reports
  add column if not exists status text not null default 'open',
  add column if not exists priority smallint not null default 1,
  add column if not exists moderator_id uuid references auth.users(id) on delete set null,
  add column if not exists reviewed_at timestamptz,
  add column if not exists moderator_note text;

alter table public.content_reports
  drop constraint if exists content_reports_status_allowed,
  drop constraint if exists content_reports_priority_allowed,
  drop constraint if exists content_reports_target_allowed,
  drop constraint if exists content_reports_reason_allowed;

alter table public.content_reports
  add constraint content_reports_status_allowed
    check (status in ('open', 'in_review', 'actioned', 'dismissed')),
  add constraint content_reports_priority_allowed
    check (priority between 1 and 3),
  add constraint content_reports_target_allowed
    check (target_type in ('post', 'profile', 'comment', 'story', 'message')),
  add constraint content_reports_reason_allowed
    check (reason in (
      'spam', 'harassment', 'hate', 'misinformation', 'copyright',
      'threats', 'self_harm', 'privacy', 'impersonation', 'child_safety', 'other'
    ));

create index content_reports_queue_idx
  on public.content_reports (status, priority desc, created_at asc);
create index content_reports_target_recent_idx
  on public.content_reports (target_type, target_id, created_at desc);

alter table public.content_reports enable row level security;
revoke all on table public.content_reports from anon, authenticated;
grant insert on table public.content_reports to authenticated;
grant select (
  id, reporter_id, target_type, target_id, reason, details, created_at, status
) on table public.content_reports to authenticated;

drop policy if exists "Users can submit reports" on public.content_reports;
drop policy if exists "Reporters and moderators can read reports" on public.content_reports;

create policy "Users can submit reports"
  on public.content_reports for insert to authenticated
  with check (reporter_id = (select auth.uid()));

create policy "Reporters and moderators can read reports"
  on public.content_reports for select to authenticated
  using (
    reporter_id = (select auth.uid())
    or app_private.is_trust_moderator()
  );

create or replace function app_private.validate_content_report()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_exists boolean := false;
  v_distinct_reporters integer := 0;
  v_recent_reports integer := 0;
begin
  if new.reporter_id is distinct from (select auth.uid()) then
    raise exception 'You can only submit reports for your own account';
  end if;

  select count(*) into v_recent_reports
  from public.content_reports r
  where r.reporter_id = new.reporter_id
    and r.created_at > now() - interval '24 hours';

  if v_recent_reports >= 20 then
    raise exception 'Report limit reached. Try again later.';
  end if;

  case new.target_type
    when 'post' then
      select exists(select 1 from public.posts p where p.id = new.target_id)
        into v_exists;
    when 'profile' then
      select exists(select 1 from public.profiles p where p.id = new.target_id)
        into v_exists;
    when 'comment' then
      select exists(select 1 from public.post_comments c where c.id = new.target_id)
        into v_exists;
    when 'story' then
      select exists(select 1 from public.stories s where s.id = new.target_id)
        into v_exists;
    when 'message' then
      select exists(
        select 1
        from public.messages m
        join public.conversation_members cm
          on cm.conversation_id = m.conversation_id
        where m.id = new.target_id
          and cm.user_id = (select auth.uid())
      ) into v_exists;
    else
      v_exists := false;
  end case;

  if not v_exists then
    raise exception 'The reported content could not be found';
  end if;

  if new.target_type = 'profile' and new.target_id = new.reporter_id then
    raise exception 'You cannot report your own profile';
  end if;

  select count(distinct r.reporter_id)
    into v_distinct_reporters
  from public.content_reports r
  where r.target_type = new.target_type
    and r.target_id = new.target_id
    and r.created_at > now() - interval '48 hours';

  new.priority := case
    when v_distinct_reporters >= 4 then 3
    when v_distinct_reporters >= 2 then 2
    else 1
  end;

  return new;
end;
$$;

revoke all on function app_private.validate_content_report() from public, anon, authenticated;

drop trigger if exists content_reports_validate_before_insert on public.content_reports;
create trigger content_reports_validate_before_insert
  before insert on public.content_reports
  for each row execute function app_private.validate_content_report();

create or replace function public.get_moderation_queue(p_limit integer default 50)
returns table (
  report_id uuid,
  target_type text,
  target_id uuid,
  reason text,
  details text,
  status text,
  priority smallint,
  report_count bigint,
  created_at timestamptz,
  target_author_id uuid,
  target_preview text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not app_private.is_trust_moderator() then
    raise exception 'Moderator access required' using errcode = '42501';
  end if;

  return query
  with report_summary as (
    select
      r.target_type,
      r.target_id,
      count(distinct r.reporter_id) filter (
        where r.created_at > now() - interval '48 hours'
      ) as recent_reporters
    from public.content_reports r
    where r.status in ('open', 'in_review')
    group by r.target_type, r.target_id
  )
  select
    r.id,
    r.target_type,
    r.target_id,
    r.reason,
    r.details,
    r.status,
    greatest(r.priority, case
      when coalesce(rs.recent_reporters, 0) >= 5 then 3
      when coalesce(rs.recent_reporters, 0) >= 3 then 2
      else 1
    end)::smallint,
    coalesce(rs.recent_reporters, 0)::bigint,
    r.created_at,
    case r.target_type
      when 'post' then (select p.author_id from public.posts p where p.id = r.target_id)
      when 'comment' then (select c.author_id from public.post_comments c where c.id = r.target_id)
      when 'story' then (select s.author_id from public.stories s where s.id = r.target_id)
      when 'message' then (select m.sender_id from public.messages m where m.id = r.target_id)
      when 'profile' then r.target_id
      else null
    end,
    case r.target_type
      when 'post' then (select left(p.body, 280) from public.posts p where p.id = r.target_id)
      when 'comment' then (select left(c.body, 280) from public.post_comments c where c.id = r.target_id)
      when 'story' then (select left(s.caption, 280) from public.stories s where s.id = r.target_id)
      when 'message' then (select left(m.body, 280) from public.messages m where m.id = r.target_id)
      when 'profile' then (
        select left(p.display_name || ' (@' || p.username || ')', 280)
        from public.profiles p where p.id = r.target_id
      )
      else null
    end
  from public.content_reports r
  left join report_summary rs
    on rs.target_type = r.target_type and rs.target_id = r.target_id
  where r.status in ('open', 'in_review')
  order by
    greatest(r.priority, case
      when coalesce(rs.recent_reporters, 0) >= 5 then 3
      when coalesce(rs.recent_reporters, 0) >= 3 then 2
      else 1
    end) desc,
    r.created_at asc
  limit greatest(1, least(coalesce(p_limit, 50), 100));
end;
$$;

create or replace function public.review_content_report(
  p_report_id uuid,
  p_action text,
  p_note text default null,
  p_duration_hours integer default 24
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_report public.content_reports%rowtype;
  v_subject uuid;
  v_scope text;
begin
  if not app_private.is_trust_moderator() then
    raise exception 'Moderator access required' using errcode = '42501';
  end if;

  select * into v_report
  from public.content_reports
  where id = p_report_id
  for update;

  if not found then
    raise exception 'Report not found';
  end if;
  if v_report.status not in ('open', 'in_review') then
    raise exception 'This report has already been reviewed';
  end if;
  if p_action not in (
    'dismiss', 'remove_content', 'restrict_posting',
    'restrict_commenting', 'restrict_messaging', 'suspend_account'
  ) then
    raise exception 'Unsupported moderation action';
  end if;

  case v_report.target_type
    when 'post' then
      select author_id into v_subject from public.posts where id = v_report.target_id;
    when 'comment' then
      select author_id into v_subject from public.post_comments where id = v_report.target_id;
    when 'story' then
      select author_id into v_subject from public.stories where id = v_report.target_id;
    when 'message' then
      select sender_id into v_subject from public.messages where id = v_report.target_id;
    when 'profile' then
      v_subject := v_report.target_id;
  end case;

  if p_action = 'remove_content' then
    case v_report.target_type
      when 'post' then
        update public.posts
          set moderation_hidden_at = coalesce(moderation_hidden_at, now()),
              moderation_hidden_by = (select auth.uid())
          where id = v_report.target_id;
      when 'comment' then
        update public.post_comments
          set moderation_hidden_at = coalesce(moderation_hidden_at, now()),
              moderation_hidden_by = (select auth.uid())
          where id = v_report.target_id;
      when 'story' then
        update public.stories
          set moderation_hidden_at = coalesce(moderation_hidden_at, now()),
              moderation_hidden_by = (select auth.uid())
          where id = v_report.target_id;
      when 'message' then
        update public.messages
          set moderation_hidden_at = coalesce(moderation_hidden_at, now()),
              moderation_hidden_by = (select auth.uid())
          where id = v_report.target_id;
      when 'profile' then
        update public.profiles
          set moderation_hidden_at = coalesce(moderation_hidden_at, now()),
              moderation_hidden_by = (select auth.uid())
          where id = v_report.target_id;
    end case;
  elsif p_action <> 'dismiss' then
    if v_subject is null or v_subject = (select auth.uid()) then
      raise exception 'The reported account could not be restricted';
    end if;

    v_scope := case p_action
      when 'restrict_posting' then 'posting'
      when 'restrict_commenting' then 'commenting'
      when 'restrict_messaging' then 'messaging'
      when 'suspend_account' then 'account'
    end;

    insert into app_private.account_restrictions (
      user_id, scope, reason_code, starts_at, ends_at, created_by
    ) values (
      v_subject,
      v_scope,
      v_report.reason,
      now(),
      now() + make_interval(hours => greatest(1, least(coalesce(p_duration_hours, 24), 720))),
      (select auth.uid())
    );
  end if;

  update public.content_reports
    set status = case when p_action = 'dismiss' then 'dismissed' else 'actioned' end,
        moderator_id = (select auth.uid()),
        reviewed_at = now(),
        moderator_note = nullif(left(coalesce(p_note, ''), 1000), '')
    where id = v_report.id;

  insert into app_private.moderation_audit_log (
    actor_id, action, target_type, target_id, subject_user_id,
    report_id, details
  ) values (
    (select auth.uid()),
    p_action,
    v_report.target_type,
    v_report.target_id,
    v_subject,
    v_report.id,
    jsonb_build_object(
      'reason', v_report.reason,
      'duration_hours', greatest(1, least(coalesce(p_duration_hours, 24), 720)),
      'note', nullif(left(coalesce(p_note, ''), 1000), '')
    )
  );
end;
$$;

create table public.moderation_appeals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  restriction_id uuid not null references app_private.account_restrictions(id) on delete cascade,
  reason text not null,
  status text not null default 'open'
    check (status in ('open', 'accepted', 'rejected')),
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  review_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (char_length(btrim(reason)) between 10 and 2000)
);

create unique index moderation_appeals_one_open_per_restriction
  on public.moderation_appeals (restriction_id)
  where status = 'open';
create index moderation_appeals_queue_idx
  on public.moderation_appeals (status, created_at asc);

alter table public.moderation_appeals enable row level security;
revoke all on table public.moderation_appeals from anon, authenticated;
grant select (
  id, user_id, restriction_id, reason, status, created_at, updated_at
) on table public.moderation_appeals to authenticated;

create policy "Users and moderators can read appeals"
  on public.moderation_appeals for select to authenticated
  using (
    user_id = (select auth.uid())
    or app_private.is_trust_moderator()
  );

create or replace function public.get_my_trust_status()
returns table (
  scope text,
  reason_code text,
  starts_at timestamptz,
  ends_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select r.scope, r.reason_code, r.starts_at, r.ends_at
  from app_private.account_restrictions r
  where r.user_id = (select auth.uid())
    and r.lifted_at is null
    and r.starts_at <= now()
    and (r.ends_at is null or r.ends_at > now())
  order by r.starts_at desc;
$$;

create or replace function public.submit_moderation_appeal(p_reason text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_restriction_id uuid;
  v_appeal_id uuid;
begin
  if (select auth.uid()) is null then
    raise exception 'Sign in to submit an appeal' using errcode = '42501';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) not between 10 and 2000 then
    raise exception 'Appeal text must contain 10–2000 characters';
  end if;

  select r.id into v_restriction_id
  from app_private.account_restrictions r
  where r.user_id = (select auth.uid())
    and r.lifted_at is null
    and r.starts_at <= now()
    and (r.ends_at is null or r.ends_at > now())
  order by r.starts_at desc
  limit 1;

  if v_restriction_id is null then
    raise exception 'There is no active restriction to appeal';
  end if;

  insert into public.moderation_appeals (user_id, restriction_id, reason)
  values ((select auth.uid()), v_restriction_id, btrim(p_reason))
  returning id into v_appeal_id;

  return v_appeal_id;
end;
$$;

create or replace function public.get_moderation_appeals_queue(p_limit integer default 50)
returns table (
  appeal_id uuid,
  user_id uuid,
  restriction_id uuid,
  reason text,
  status text,
  created_at timestamptz,
  restriction_scope text,
  restriction_ends_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not app_private.is_trust_moderator() then
    raise exception 'Moderator access required' using errcode = '42501';
  end if;

  return query
  select a.id, a.user_id, a.restriction_id, a.reason, a.status, a.created_at,
         r.scope, r.ends_at
  from public.moderation_appeals a
  join app_private.account_restrictions r on r.id = a.restriction_id
  where a.status = 'open'
  order by a.created_at asc
  limit greatest(1, least(coalesce(p_limit, 50), 100));
end;
$$;

create or replace function public.review_moderation_appeal(
  p_appeal_id uuid,
  p_decision text,
  p_note text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_appeal public.moderation_appeals%rowtype;
begin
  if not app_private.is_trust_moderator() then
    raise exception 'Moderator access required' using errcode = '42501';
  end if;
  if p_decision not in ('accepted', 'rejected') then
    raise exception 'Decision must be accepted or rejected';
  end if;

  select * into v_appeal
  from public.moderation_appeals
  where id = p_appeal_id
  for update;

  if not found or v_appeal.status <> 'open' then
    raise exception 'Open appeal not found';
  end if;

  update public.moderation_appeals
    set status = p_decision,
        reviewed_by = (select auth.uid()),
        reviewed_at = now(),
        review_note = nullif(left(coalesce(p_note, ''), 1000), ''),
        updated_at = now()
    where id = v_appeal.id;

  if p_decision = 'accepted' then
    update app_private.account_restrictions
      set lifted_at = now(), lifted_by = (select auth.uid())
      where id = v_appeal.restriction_id
        and lifted_at is null;
  end if;

  insert into app_private.moderation_audit_log (
    actor_id, action, target_type, target_id, subject_user_id, appeal_id, details
  ) values (
    (select auth.uid()), 'appeal_' || p_decision, 'restriction',
    v_appeal.restriction_id, v_appeal.user_id, v_appeal.id,
    jsonb_build_object('note', nullif(left(coalesce(p_note, ''), 1000), ''))
  );
end;
$$;

-- Every moderator-facing endpoint enforces the moderator role inside SQL.
revoke all on function public.get_moderation_queue(integer) from public, anon;
revoke all on function public.review_content_report(uuid, text, text, integer) from public, anon;
revoke all on function public.get_moderation_appeals_queue(integer) from public, anon;
revoke all on function public.review_moderation_appeal(uuid, text, text) from public, anon;
revoke all on function public.get_my_trust_status() from public, anon;
revoke all on function public.submit_moderation_appeal(text) from public, anon;
grant execute on function public.get_moderation_queue(integer) to authenticated;
grant execute on function public.review_content_report(uuid, text, text, integer) to authenticated;
grant execute on function public.get_moderation_appeals_queue(integer) to authenticated;
grant execute on function public.review_moderation_appeal(uuid, text, text) to authenticated;
grant execute on function public.get_my_trust_status() to authenticated;
grant execute on function public.submit_moderation_appeal(text) to authenticated;

-- Preserve the existing ability for either side to evaluate a block
-- relationship inside visibility policies. The rows remain scoped to the
-- current user's relationships only.
drop policy if exists "Users can inspect blocks involving themselves" on public.user_blocks;
create policy "Users can inspect blocks involving themselves"
  on public.user_blocks for select to authenticated
  using (
    blocker_id = (select auth.uid())
    or blocked_id = (select auth.uid())
  );

-- New posts and stories should not be created by restricted accounts.
drop policy if exists "Users can create their own posts" on public.posts;
create policy "Users can create their own posts"
  on public.posts for insert to authenticated
  with check (
    (select auth.uid()) is not null
    and (select auth.uid()) = author_id
    and not app_private.is_current_user_restricted('posting')
  );

drop policy if exists "Users can update their own posts" on public.posts;
create policy "Users can update their own posts"
  on public.posts for update to authenticated
  using (
    (select auth.uid()) is not null
    and (select auth.uid()) = author_id
    and not app_private.is_current_user_restricted('posting')
  )
  with check (
    (select auth.uid()) is not null
    and (select auth.uid()) = author_id
    and not app_private.is_current_user_restricted('posting')
  );

drop policy if exists "Users can publish their own stories" on public.stories;
create policy "Users can publish their own stories"
  on public.stories for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and not app_private.is_current_user_restricted('posting')
    and expires_at > now()
    and expires_at <= created_at + interval '24 hours'
    and (storage.foldername(storage_path))[1] = ((select auth.uid()))::text
    and exists (
      select 1 from storage.objects o
      where o.bucket_id = 'hellodev-media'
        and o.name = stories.storage_path
        and o.owner_id = ((select auth.uid()))::text
    )
  );

-- Apply the same account restrictions to comments, follows and messages.
drop policy if exists "Users can comment on visible posts" on public.post_comments;
create policy "Users can comment on visible posts"
  on public.post_comments for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and not app_private.is_current_user_restricted('commenting')
    and exists (
      select 1
      from public.posts p
      join public.profiles owner_profile on owner_profile.id = p.author_id
      where p.id = post_comments.post_id
        and (
          p.author_id = (select auth.uid())
          or owner_profile.allow_comments_from = 'everyone'
          or (
            owner_profile.allow_comments_from = 'followers'
            and exists (
              select 1 from public.follows f
              where f.follower_id = (select auth.uid())
                and f.following_id = p.author_id
                and f.status = 'accepted'
            )
          )
        )
    )
  );

drop policy if exists "Comments are visible with their post" on public.post_comments;
create policy "Comments are visible with their post"
  on public.post_comments for select to authenticated
  using (
    moderation_hidden_at is null
    and exists (select 1 from public.posts p where p.id = post_id)
    and not app_private.viewer_muted_author(author_id)
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = (select auth.uid()) and b.blocked_id = author_id)
         or (b.blocker_id = author_id and b.blocked_id = (select auth.uid()))
    )
    and not exists (
      select 1 from public.muted_keywords k
      where k.user_id = (select auth.uid())
        and strpos(lower(post_comments.body), k.keyword) > 0
    )
  );

drop policy if exists "Authors can edit their own comments" on public.post_comments;
create policy "Authors can edit their own comments"
  on public.post_comments for update to authenticated
  using (
    author_id = (select auth.uid())
    and not app_private.is_current_user_restricted('commenting')
  )
  with check (
    author_id = (select auth.uid())
    and not app_private.is_current_user_restricted('commenting')
  );

drop policy if exists "Users can like visible posts" on public.post_likes;
create policy "Users can like visible posts"
  on public.post_likes for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and not app_private.is_current_user_restricted('following')
    and exists (select 1 from public.posts p where p.id = post_id)
  );

drop policy if exists "Users can follow accounts" on public.follows;
create policy "Users can follow accounts"
  on public.follows for insert to authenticated
  with check (
    follower_id = (select auth.uid())
    and follower_id <> following_id
    and not app_private.is_current_user_restricted('following')
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = follower_id and b.blocked_id = following_id)
         or (b.blocker_id = following_id and b.blocked_id = follower_id)
    )
    and status = case
      when exists (
        select 1 from public.profiles p
        where p.id = following_id and p.is_private
      ) then 'pending'
      else 'accepted'
    end
  );

drop policy if exists "Conversation members can send messages as themselves" on public.messages;
create policy "Conversation members can send messages as themselves"
  on public.messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and public.can_send_to_conversation(conversation_id)
    and not app_private.is_current_user_restricted('messaging')
  );

drop policy if exists "Conversation members can read messages" on public.messages;
create policy "Conversation members can read messages"
  on public.messages for select to authenticated
  using (
    public.is_conversation_member(conversation_id)
    and moderation_hidden_at is null
  );

-- Mute-aware feed and story visibility; moderation-hidden content is never served.
drop policy if exists "Visible posts are readable" on public.posts;
create policy "Visible posts are readable"
  on public.posts for select to anon, authenticated
  using (
    moderation_hidden_at is null
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = (select auth.uid()) and b.blocked_id = author_id)
         or (b.blocker_id = author_id and b.blocked_id = (select auth.uid()))
    )
    and not app_private.viewer_muted_author(author_id)
    and exists (
      select 1 from public.profiles p
      where p.id = author_id
        and p.moderation_hidden_at is null
        and (
          author_id = (select auth.uid())
          or (p.is_private = false and visibility = 'public')
          or exists (
            select 1 from public.follows f
            where f.follower_id = (select auth.uid())
              and f.following_id = author_id
              and f.status = 'accepted'
          )
        )
    )
  );

drop policy if exists "Profiles are publicly readable" on public.profiles;
create policy "Profiles are publicly readable"
  on public.profiles for select to anon, authenticated
  using (id = (select auth.uid()) or moderation_hidden_at is null);

drop policy if exists "Active stories are visible to the author and allowed audience" on public.stories;
create policy "Active stories are visible to the author and allowed audience"
  on public.stories for select to authenticated
  using (
    expires_at > now()
    and moderation_hidden_at is null
    and not app_private.viewer_muted_author(author_id)
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = (select auth.uid()) and b.blocked_id = author_id)
         or (b.blocker_id = author_id and b.blocked_id = (select auth.uid()))
    )
    and (
      author_id = (select auth.uid())
      or exists (
        select 1 from public.profiles p
        where p.id = author_id and p.is_private = false
          and p.moderation_hidden_at is null
      )
      or exists (
        select 1 from public.follows f
        where f.follower_id = (select auth.uid())
          and f.following_id = author_id
          and f.status = 'accepted'
      )
    )
  );

-- The queue exposes only content snippets and the identifiers needed to review.
-- Internal reporter identity and moderator notes remain in privileged SQL.
commit;
;
