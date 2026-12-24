
begin;

-- Curated topic interests used by the For You ranking model.
create table public.user_topic_follows (
  user_id uuid not null references public.profiles(id) on delete cascade,
  topic_id uuid not null references public.creator_topics(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, topic_id)
);
create index user_topic_follows_topic_idx
  on public.user_topic_follows (topic_id, created_at desc);

alter table public.user_topic_follows enable row level security;
revoke all on table public.user_topic_follows from anon, authenticated;
grant select, insert, delete on table public.user_topic_follows to authenticated;

create policy "Users can view their followed topics"
  on public.user_topic_follows for select to authenticated
  using (user_id = (select auth.uid()));
create policy "Users can follow active topics"
  on public.user_topic_follows for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.creator_topics t
      where t.id = topic_id and t.is_active = true
    )
  );
create policy "Users can unfollow their topics"
  on public.user_topic_follows for delete to authenticated
  using (user_id = (select auth.uid()));

-- Explicit feedback suppresses a post from the account's discovery surfaces.
create table public.user_post_feedback (
  user_id uuid not null references public.profiles(id) on delete cascade,
  post_id uuid not null references public.posts(id) on delete cascade,
  feedback text not null default 'not_interested',
  created_at timestamptz not null default now(),
  primary key (user_id, post_id),
  constraint user_post_feedback_type_allowed
    check (feedback in ('not_interested'))
);
create index user_post_feedback_post_idx
  on public.user_post_feedback (post_id, user_id);

alter table public.user_post_feedback enable row level security;
revoke all on table public.user_post_feedback from anon, authenticated;
grant select, insert, update, delete on table public.user_post_feedback to authenticated;

create policy "Users can view their own feed feedback"
  on public.user_post_feedback for select to authenticated
  using (user_id = (select auth.uid()));
create policy "Users can give feedback on visible posts"
  on public.user_post_feedback for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (select 1 from public.posts p where p.id = post_id)
  );
create policy "Users can update their own feed feedback"
  on public.user_post_feedback for update to authenticated
  using (user_id = (select auth.uid()))
  with check (
    user_id = (select auth.uid())
    and exists (select 1 from public.posts p where p.id = post_id)
  );
create policy "Users can remove their own feed feedback"
  on public.user_post_feedback for delete to authenticated
  using (user_id = (select auth.uid()));

-- Stable 15% chronological holdout makes the first ranking iteration measurable.
create table public.feed_experiment_assignments (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  variant text not null default 'balanced_v1',
  default_feed_mode text not null default 'recommended',
  assigned_at timestamptz not null default now(),
  constraint feed_experiment_variant_allowed
    check (variant in ('balanced_v1', 'chronological_control_v1')),
  constraint feed_default_mode_allowed
    check (default_feed_mode in ('recommended', 'latest', 'following'))
);

alter table public.feed_experiment_assignments enable row level security;
revoke all on table public.feed_experiment_assignments from anon, authenticated;
grant select on table public.feed_experiment_assignments to authenticated;
grant update (default_feed_mode) on table public.feed_experiment_assignments to authenticated;

create policy "Users can read their feed preferences"
  on public.feed_experiment_assignments for select to authenticated
  using (user_id = (select auth.uid()));
create policy "Users can update only their default feed mode"
  on public.feed_experiment_assignments for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create or replace function app_private.assign_feed_experiment_variant()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
begin
  insert into public.feed_experiment_assignments (user_id, variant)
  values (
    new.id,
    case
      when pg_catalog.mod(
        pg_catalog.abs(pg_catalog.hashtext(new.id::text)::bigint),
        100
      ) < 15 then 'chronological_control_v1'
      else 'balanced_v1'
    end
  )
  on conflict (user_id) do nothing;
  return new;
end;
$function$;

revoke all on function app_private.assign_feed_experiment_variant()
  from public, anon, authenticated, service_role;

drop trigger if exists profiles_assign_feed_experiment_variant on public.profiles;
create trigger profiles_assign_feed_experiment_variant
  after insert on public.profiles
  for each row execute function app_private.assign_feed_experiment_variant();

insert into public.feed_experiment_assignments (user_id, variant)
select
  p.id,
  case
    when pg_catalog.mod(
      pg_catalog.abs(pg_catalog.hashtext(p.id::text)::bigint),
      100
    ) < 15 then 'chronological_control_v1'
    else 'balanced_v1'
  end
from public.profiles p
on conflict (user_id) do nothing;

-- Log feed items served with their rank and version, not a fabricated view count.
create table public.feed_delivery_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  post_id uuid not null references public.posts(id) on delete cascade,
  feed_mode text not null,
  ranking_variant text not null,
  position smallint not null,
  ranking_score numeric(8, 2) not null default 0,
  delivered_on date not null default (timezone('utc', now())::date),
  delivered_at timestamptz not null default now(),
  constraint feed_delivery_mode_allowed
    check (feed_mode in ('recommended', 'latest', 'following')),
  constraint feed_delivery_variant_allowed
    check (
      ranking_variant in (
        'balanced_v1',
        'chronological_control_v1',
        'latest_control_v1',
        'following_chronological_v1'
      )
    ),
  constraint feed_delivery_position_valid check (position between 1 and 100),
  constraint feed_delivery_score_nonnegative check (ranking_score >= 0),
  constraint feed_delivery_once_per_day
    unique (user_id, post_id, feed_mode, ranking_variant, delivered_on)
);
create index feed_delivery_user_recent_idx
  on public.feed_delivery_events (user_id, delivered_at desc);
create index feed_delivery_post_recent_idx
  on public.feed_delivery_events (post_id, delivered_at desc);

alter table public.feed_delivery_events enable row level security;
revoke all on table public.feed_delivery_events from anon, authenticated;
grant select, insert on table public.feed_delivery_events to authenticated;

create policy "Users can view their own feed delivery history"
  on public.feed_delivery_events for select to authenticated
  using (user_id = (select auth.uid()));
create policy "Users can record only their own feed deliveries"
  on public.feed_delivery_events for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (select 1 from public.posts p where p.id = post_id)
  );

-- Engagement is linked to the most recent matching feed delivery within seven days.
create table public.feed_engagement_events (
  id uuid primary key default gen_random_uuid(),
  delivery_id uuid not null references public.feed_delivery_events(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  post_id uuid not null references public.posts(id) on delete cascade,
  event_type text not null,
  created_at timestamptz not null default now(),
  constraint feed_engagement_type_allowed
    check (event_type in ('like', 'comment', 'save', 'repost', 'not_interested')),
  constraint feed_engagement_once_per_delivery
    unique (delivery_id, event_type)
);
create index feed_engagement_variant_analysis_idx
  on public.feed_engagement_events (event_type, created_at desc);

alter table public.feed_engagement_events enable row level security;
revoke all on table public.feed_engagement_events from anon, authenticated;
grant select on table public.feed_engagement_events to authenticated;

create policy "Users can view their own feed engagement events"
  on public.feed_engagement_events for select to authenticated
  using (user_id = (select auth.uid()));

create or replace function app_private.capture_feed_engagement_event()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_user_id uuid;
  v_post_id uuid;
  v_event_type text;
  v_delivery_id uuid;
begin
  v_post_id := new.post_id;

  if tg_table_name = 'post_comments' then
    v_user_id := new.author_id;
    v_event_type := 'comment';
  else
    v_user_id := new.user_id;
    v_event_type := case tg_table_name
      when 'post_likes' then 'like'
      when 'post_saves' then 'save'
      when 'post_reposts' then 'repost'
      when 'user_post_feedback' then 'not_interested'
      else null
    end;
  end if;

  if v_user_id is null or v_post_id is null or v_event_type is null then
    return new;
  end if;

  select d.id
    into v_delivery_id
  from public.feed_delivery_events d
  where d.user_id = v_user_id
    and d.post_id = v_post_id
    and d.delivered_at >= now() - interval '7 days'
  order by d.delivered_at desc
  limit 1;

  if v_delivery_id is not null then
    insert into public.feed_engagement_events (
      delivery_id, user_id, post_id, event_type
    )
    values (v_delivery_id, v_user_id, v_post_id, v_event_type)
    on conflict (delivery_id, event_type) do nothing;
  end if;

  return new;
end;
$function$;

revoke all on function app_private.capture_feed_engagement_event()
  from public, anon, authenticated, service_role;

drop trigger if exists feed_engagement_after_like on public.post_likes;
create trigger feed_engagement_after_like
  after insert on public.post_likes
  for each row execute function app_private.capture_feed_engagement_event();

drop trigger if exists feed_engagement_after_comment on public.post_comments;
create trigger feed_engagement_after_comment
  after insert on public.post_comments
  for each row execute function app_private.capture_feed_engagement_event();

drop trigger if exists feed_engagement_after_save on public.post_saves;
create trigger feed_engagement_after_save
  after insert on public.post_saves
  for each row execute function app_private.capture_feed_engagement_event();

drop trigger if exists feed_engagement_after_repost on public.post_reposts;
create trigger feed_engagement_after_repost
  after insert on public.post_reposts
  for each row execute function app_private.capture_feed_engagement_event();

drop trigger if exists feed_engagement_after_feedback on public.user_post_feedback;
create trigger feed_engagement_after_feedback
  after insert on public.user_post_feedback
  for each row execute function app_private.capture_feed_engagement_event();

-- Retain only 45 days of delivery and linked engagement analytics.
select cron.schedule(
  'hellodev-cleanup-feed-ranking-events',
  '23 4 * * *',
  'delete from public.feed_delivery_events where delivered_at < now() - interval ''45 days'';'
);

commit;
;
