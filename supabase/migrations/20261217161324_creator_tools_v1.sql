begin;

do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    execute 'create extension pg_cron with schema pg_catalog';
  end if;
end;
$$;

grant usage on schema cron to postgres;
grant all privileges on all tables in schema cron to postgres;

create schema if not exists app_private;
revoke all on schema app_private from public, anon, authenticated;

create table if not exists public.creator_topics (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  label text not null,
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint creator_topics_slug_format check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  constraint creator_topics_label_length check (char_length(btrim(label)) between 2 and 40)
);

alter table public.creator_topics enable row level security;
revoke all on table public.creator_topics from anon, authenticated;
grant select on table public.creator_topics to authenticated;
drop policy if exists "Signed-in creators can browse active topics" on public.creator_topics;
create policy "Signed-in creators can browse active topics"
  on public.creator_topics for select to authenticated
  using (is_active = true);

insert into public.creator_topics (slug, label, sort_order)
values
  ('ai-ml', 'AI & Machine Learning', 1),
  ('android', 'Android', 2),
  ('backend', 'Backend', 3),
  ('cloud-devops', 'Cloud & DevOps', 4),
  ('cybersecurity', 'Cybersecurity', 5),
  ('data-engineering', 'Data Engineering', 6),
  ('flutter-dart', 'Flutter & Dart', 7),
  ('frontend-web', 'Frontend & Web', 8),
  ('open-source', 'Open Source', 9),
  ('product-design', 'Product & UI Design', 10),
  ('python', 'Python', 11),
  ('startups', 'Startups', 12)
on conflict (slug) do update
set label = excluded.label, sort_order = excluded.sort_order, is_active = true;

alter table public.post_media
  add column if not exists alt_text text,
  add column if not exists transcript text;
alter table public.post_media
  drop constraint if exists post_media_alt_text_length;
alter table public.post_media
  add constraint post_media_alt_text_length check (alt_text is null or char_length(alt_text) <= 500);
alter table public.post_media
  drop constraint if exists post_media_transcript_length;
alter table public.post_media
  add constraint post_media_transcript_length check (transcript is null or char_length(transcript) <= 10000);

create table if not exists public.post_topic_tags (
  post_id uuid not null references public.posts(id) on delete cascade,
  topic_id uuid not null references public.creator_topics(id) on delete restrict,
  added_at timestamptz not null default now(),
  primary key (post_id, topic_id)
);
create index if not exists post_topic_tags_topic_post_idx
  on public.post_topic_tags (topic_id, post_id);

alter table public.post_topic_tags enable row level security;
revoke all on table public.post_topic_tags from anon, authenticated;
grant select on table public.post_topic_tags to anon, authenticated;
grant insert, delete on table public.post_topic_tags to authenticated;
drop policy if exists "Topics follow the parent post visibility" on public.post_topic_tags;
create policy "Topics follow the parent post visibility"
  on public.post_topic_tags for select to anon, authenticated
  using (exists (select 1 from public.posts p where p.id = post_id));
drop policy if exists "Authors can tag their own posts" on public.post_topic_tags;
create policy "Authors can tag their own posts"
  on public.post_topic_tags for insert to authenticated
  with check (
    exists (select 1 from public.posts p where p.id = post_id and p.author_id = (select auth.uid()))
    and exists (select 1 from public.creator_topics t where t.id = topic_id and t.is_active = true)
  );
drop policy if exists "Authors can remove topic tags from their posts" on public.post_topic_tags;
create policy "Authors can remove topic tags from their posts"
  on public.post_topic_tags for delete to authenticated
  using (exists (select 1 from public.posts p where p.id = post_id and p.author_id = (select auth.uid())));

create table if not exists public.creator_drafts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  post_type text not null default 'project_showcase',
  post_format text not null default 'post',
  title text,
  body text not null default '',
  repository_url text,
  project_url text,
  tech_stack text[] not null default '{}',
  topic_slugs text[] not null default '{}',
  visibility text not null default 'public',
  media jsonb not null default '[]'::jsonb,
  status text not null default 'draft',
  scheduled_at timestamptz,
  published_post_id uuid references public.posts(id) on delete set null,
  attempt_count integer not null default 0,
  last_error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint creator_drafts_type_allowed check (post_type in ('build_log', 'project_showcase', 'technical_discussion', 'collaboration_request')),
  constraint creator_drafts_format_allowed check (post_format in ('post', 'reel')),
  constraint creator_drafts_visibility_allowed check (visibility in ('public', 'followers')),
  constraint creator_drafts_title_length check (title is null or char_length(btrim(title)) between 1 and 120),
  constraint creator_drafts_body_length check (char_length(body) <= 3000),
  constraint creator_drafts_tech_stack_limit check (cardinality(tech_stack) <= 8),
  constraint creator_drafts_topic_limit check (cardinality(topic_slugs) <= 5),
  constraint creator_drafts_media_array check (jsonb_typeof(media) = 'array' and jsonb_array_length(media) <= 10),
  constraint creator_drafts_status_allowed check (status in ('draft', 'scheduled', 'published', 'failed')),
  constraint creator_drafts_scheduled_time check (
    (status in ('scheduled', 'failed') and scheduled_at is not null)
    or (status in ('draft', 'published') and scheduled_at is null)
  ),
  constraint creator_drafts_publish_reference check (
    (status = 'published' and published_post_id is not null)
    or (status <> 'published' and published_post_id is null)
  ),
  constraint creator_drafts_attempt_count check (attempt_count between 0 and 3),
  constraint creator_drafts_last_error_length check (last_error is null or char_length(last_error) <= 500)
);

create index if not exists creator_drafts_author_status_updated_idx
  on public.creator_drafts (author_id, status, updated_at desc);
create index if not exists creator_drafts_due_idx
  on public.creator_drafts (scheduled_at) where status = 'scheduled';
create index if not exists creator_drafts_published_post_idx
  on public.creator_drafts (published_post_id) where published_post_id is not null;

alter table public.creator_drafts enable row level security;
revoke all on table public.creator_drafts from anon, authenticated;
grant select, insert, update, delete on table public.creator_drafts to authenticated;

drop policy if exists "Creators can read their own drafts" on public.creator_drafts;
create policy "Creators can read their own drafts"
  on public.creator_drafts for select to authenticated
  using (author_id = (select auth.uid()));
drop policy if exists "Creators can create their own drafts" on public.creator_drafts;
create policy "Creators can create their own drafts"
  on public.creator_drafts for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and status in ('draft', 'scheduled')
    and published_post_id is null
    and not exists (
      select 1 from jsonb_array_elements(media) as media_item(value)
      where split_part(coalesce(value->>'storage_path', ''), '/', 1) <> (select auth.uid())::text
         or split_part(coalesce(value->>'storage_path', ''), '/', 2) <> 'creator-drafts'
         or (
           nullif(value->>'thumbnail_path', '') is not null
           and (
             split_part(value->>'thumbnail_path', '/', 1) <> (select auth.uid())::text
             or split_part(value->>'thumbnail_path', '/', 2) <> 'creator-drafts'
           )
         )
    )
  );
drop policy if exists "Creators can update their own drafts" on public.creator_drafts;
create policy "Creators can update their own drafts"
  on public.creator_drafts for update to authenticated
  using (author_id = (select auth.uid()) and status in ('draft', 'scheduled', 'failed') and published_post_id is null)
  with check (
    author_id = (select auth.uid())
    and status in ('draft', 'scheduled', 'failed')
    and published_post_id is null
    and not exists (
      select 1 from jsonb_array_elements(media) as media_item(value)
      where split_part(coalesce(value->>'storage_path', ''), '/', 1) <> (select auth.uid())::text
         or split_part(coalesce(value->>'storage_path', ''), '/', 2) <> 'creator-drafts'
         or (
           nullif(value->>'thumbnail_path', '') is not null
           and (
             split_part(value->>'thumbnail_path', '/', 1) <> (select auth.uid())::text
             or split_part(value->>'thumbnail_path', '/', 2) <> 'creator-drafts'
           )
         )
    )
  );
drop policy if exists "Creators can delete their own unpublished drafts" on public.creator_drafts;
create policy "Creators can delete their own unpublished drafts"
  on public.creator_drafts for delete to authenticated
  using (author_id = (select auth.uid()) and status in ('draft', 'scheduled', 'failed') and published_post_id is null);

drop policy if exists "Owners and visible content can read media" on storage.objects;
create policy "Owners and visible content can read media"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'hellodev-media'
    and (
      owner_id = (select auth.uid())::text
      or exists (select 1 from public.post_media pm where pm.storage_path = name or pm.thumbnail_path = name)
      or exists (select 1 from public.stories s where s.storage_path = name)
    )
  );

create or replace function public.publish_creator_draft(p_draft_id uuid)
returns uuid language plpgsql security invoker set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_draft public.creator_drafts%rowtype;
  v_post_id uuid;
  v_media jsonb;
begin
  if v_user_id is null then raise exception 'Sign in before publishing a draft.'; end if;
  select * into v_draft
  from public.creator_drafts
  where id = p_draft_id and author_id = v_user_id and status in ('draft', 'scheduled', 'failed')
  for update;
  if not found then raise exception 'This draft is unavailable or has already been published.'; end if;
  if char_length(btrim(v_draft.body)) = 0 then raise exception 'Add a caption before publishing this draft.'; end if;
  if v_draft.post_format = 'reel' and (
    jsonb_array_length(v_draft.media) <> 1 or v_draft.media->0->>'media_type' <> 'video'
  ) then raise exception 'A Reel must contain exactly one video.'; end if;

  insert into public.posts (
    author_id, post_type, post_format, title, body, repository_url,
    project_url, tech_stack, visibility
  )
  values (
    v_user_id, v_draft.post_type, v_draft.post_format, v_draft.title,
    btrim(v_draft.body), v_draft.repository_url, v_draft.project_url,
    v_draft.tech_stack, v_draft.visibility
  )
  returning id into v_post_id;

  for v_media in select value from jsonb_array_elements(v_draft.media) as item(value)
  loop
    insert into public.post_media (
      post_id, storage_path, media_type, thumbnail_path, alt_text, transcript, sort_order
    )
    values (
      v_post_id, v_media->>'storage_path', v_media->>'media_type',
      nullif(v_media->>'thumbnail_path', ''),
      nullif(btrim(v_media->>'alt_text'), ''),
      nullif(btrim(v_media->>'transcript'), ''),
      coalesce((v_media->>'sort_order')::integer, 0)
    );
  end loop;

  insert into public.post_topic_tags (post_id, topic_id)
  select v_post_id, t.id from public.creator_topics t
  where t.slug = any(v_draft.topic_slugs) and t.is_active = true
  on conflict do nothing;

  update public.creator_drafts
  set status = 'published', scheduled_at = null, published_post_id = v_post_id,
      last_error = null, updated_at = now()
  where id = v_draft.id and author_id = v_user_id;
  return v_post_id;
end;
$$;
revoke all on function public.publish_creator_draft(uuid) from public, anon;
grant execute on function public.publish_creator_draft(uuid) to authenticated;

create or replace function app_private.publish_due_creator_drafts()
returns integer language plpgsql security definer set search_path = ''
as $$
declare
  v_draft public.creator_drafts%rowtype;
  v_post_id uuid;
  v_media jsonb;
  v_published integer := 0;
begin
  for v_draft in
    select * from public.creator_drafts
    where status = 'scheduled' and scheduled_at <= now() and attempt_count < 3
    order by scheduled_at asc
    limit 20
    for update skip locked
  loop
    begin
      if char_length(btrim(v_draft.body)) = 0 then raise exception 'Add a caption before scheduling this draft.'; end if;
      if v_draft.post_format = 'reel' and (
        jsonb_array_length(v_draft.media) <> 1 or v_draft.media->0->>'media_type' <> 'video'
      ) then raise exception 'A Reel must contain exactly one video.'; end if;

      insert into public.posts (
        author_id, post_type, post_format, title, body, repository_url,
        project_url, tech_stack, visibility
      )
      values (
        v_draft.author_id, v_draft.post_type, v_draft.post_format,
        v_draft.title, btrim(v_draft.body), v_draft.repository_url,
        v_draft.project_url, v_draft.tech_stack, v_draft.visibility
      )
      returning id into v_post_id;

      for v_media in select value from jsonb_array_elements(v_draft.media) as item(value)
      loop
        insert into public.post_media (
          post_id, storage_path, media_type, thumbnail_path, alt_text, transcript, sort_order
        )
        values (
          v_post_id, v_media->>'storage_path', v_media->>'media_type',
          nullif(v_media->>'thumbnail_path', ''),
          nullif(btrim(v_media->>'alt_text'), ''),
          nullif(btrim(v_media->>'transcript'), ''),
          coalesce((v_media->>'sort_order')::integer, 0)
        );
      end loop;

      insert into public.post_topic_tags (post_id, topic_id)
      select v_post_id, t.id from public.creator_topics t
      where t.slug = any(v_draft.topic_slugs) and t.is_active = true
      on conflict do nothing;

      update public.creator_drafts
      set status = 'published', scheduled_at = null, published_post_id = v_post_id,
          last_error = null, updated_at = now()
      where id = v_draft.id;
      v_published := v_published + 1;
    exception when others then
      update public.creator_drafts
      set attempt_count = attempt_count + 1,
          status = case when attempt_count + 1 >= 3 then 'failed' else 'scheduled' end,
          last_error = left(sqlerrm, 500), updated_at = now()
      where id = v_draft.id;
    end;
  end loop;
  return v_published;
end;
$$;
revoke all on function app_private.publish_due_creator_drafts() from public, anon, authenticated;
grant execute on function app_private.publish_due_creator_drafts() to postgres;

create or replace function public.get_creator_analytics()
returns jsonb language sql stable security invoker set search_path = ''
as $$
  with daily as (
    select days.day::date as day,
      count(p.id)::integer as posts,
      coalesce(sum(p.likes_count), 0)::bigint as likes,
      coalesce(sum(p.comments_count), 0)::bigint as comments,
      coalesce(sum(p.reposts_count), 0)::bigint as reposts
    from generate_series(current_date - 6, current_date, interval '1 day') as days(day)
    left join public.posts p
      on p.author_id = (select auth.uid())
     and p.created_at >= days.day
     and p.created_at < days.day + interval '1 day'
    group by days.day
  ),
  totals as (
    select count(*)::integer as published_posts,
      coalesce(sum(likes_count), 0)::bigint as likes,
      coalesce(sum(comments_count), 0)::bigint as comments,
      coalesce(sum(reposts_count), 0)::bigint as reposts
    from public.posts where author_id = (select auth.uid())
  )
  select jsonb_build_object(
    'published_posts', totals.published_posts,
    'likes', totals.likes,
    'comments', totals.comments,
    'reposts', totals.reposts,
    'last_7_days', coalesce((
      select jsonb_agg(jsonb_build_object(
        'day', daily.day, 'posts', daily.posts, 'likes', daily.likes,
        'comments', daily.comments, 'reposts', daily.reposts
      ) order by daily.day)
      from daily
    ), '[]'::jsonb)
  )
  from totals;
$$;
revoke all on function public.get_creator_analytics() from public, anon;
grant execute on function public.get_creator_analytics() to authenticated;

select cron.schedule(
  'hellodev-publish-due-creator-drafts',
  '* * * * *',
  'select app_private.publish_due_creator_drafts();'
);

commit;