begin;

-- Social graph and account visibility.
alter table public.profiles
  add column if not exists is_private boolean not null default false;

-- Keep the existing post_type taxonomy (build log, showcase, discussion,
-- collaboration) and add a separate presentation format.
alter table public.posts
  add column if not exists post_format text not null default 'post',
  add column if not exists visibility text not null default 'public',
  add column if not exists likes_count integer not null default 0,
  add column if not exists comments_count integer not null default 0,
  add column if not exists reposts_count integer not null default 0,
  add column if not exists views_count integer not null default 0;

alter table public.posts
  drop constraint if exists posts_body_length;

alter table public.posts
  add constraint posts_body_length
    check (char_length(btrim(body)) between 1 and 3000),
  add constraint posts_post_format_allowed
    check (post_format in ('post', 'reel')),
  add constraint posts_visibility_allowed
    check (visibility in ('public', 'followers')),
  add constraint posts_engagement_counts_nonnegative
    check (
      likes_count >= 0
      and comments_count >= 0
      and reposts_count >= 0
      and views_count >= 0
    );

-- Engagement counters are exclusively trigger-maintained. Restrict client
-- writes to content columns so an authenticated user cannot forge counts.
revoke insert, update on table public.posts from authenticated;
grant insert (
  author_id,
  post_type,
  title,
  body,
  repository_url,
  project_url,
  tech_stack,
  post_format,
  visibility
) on table public.posts to authenticated;
grant update (
  post_type,
  title,
  body,
  repository_url,
  project_url,
  tech_stack,
  visibility
) on table public.posts to authenticated;

create index posts_format_created_at_idx
  on public.posts (post_format, created_at desc);

create index posts_public_discovery_idx
  on public.posts (visibility, post_format, created_at desc);

create table public.follows (
  follower_id uuid not null references public.profiles (id) on delete cascade,
  following_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'accepted',
  created_at timestamptz not null default now(),
  accepted_at timestamptz,
  primary key (follower_id, following_id),
  constraint follows_no_self_follow check (follower_id <> following_id),
  constraint follows_status_allowed check (status in ('pending', 'accepted'))
);

create index follows_following_status_idx
  on public.follows (following_id, status, created_at desc);

create table public.post_media (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts (id) on delete cascade,
  storage_path text not null unique,
  media_type text not null,
  thumbnail_path text,
  width integer,
  height integer,
  duration_seconds numeric(8, 2),
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  constraint post_media_type_allowed check (media_type in ('image', 'video')),
  constraint post_media_dimensions_positive
    check (
      (width is null or width > 0)
      and (height is null or height > 0)
      and (duration_seconds is null or duration_seconds >= 0)
    ),
  constraint post_media_sort_order_nonnegative check (sort_order >= 0)
);

create index post_media_post_order_idx
  on public.post_media (post_id, sort_order, created_at);

create table public.post_likes (
  post_id uuid not null references public.posts (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

create index post_likes_user_created_idx
  on public.post_likes (user_id, created_at desc);

create table public.post_comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  parent_id uuid references public.post_comments (id) on delete cascade,
  body text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint post_comments_body_length
    check (char_length(btrim(body)) between 1 and 1000)
);

create index post_comments_post_created_idx
  on public.post_comments (post_id, created_at asc);

create index post_comments_author_created_idx
  on public.post_comments (author_id, created_at desc);

create table public.post_saves (
  post_id uuid not null references public.posts (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

create index post_saves_user_created_idx
  on public.post_saves (user_id, created_at desc);

create table public.post_reposts (
  post_id uuid not null references public.posts (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  note text,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id),
  constraint post_reposts_note_length
    check (note is null or char_length(note) <= 280)
);

create index post_reposts_user_created_idx
  on public.post_reposts (user_id, created_at desc);

create table public.stories (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles (id) on delete cascade,
  storage_path text not null unique,
  media_type text not null,
  caption text not null default '',
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '24 hours'),
  views_count integer not null default 0,
  constraint stories_media_type_allowed check (media_type in ('image', 'video')),
  constraint stories_caption_length check (char_length(caption) <= 280),
  constraint stories_expiry_valid check (
    expires_at > created_at
    and expires_at <= created_at + interval '24 hours'
  ),
  constraint stories_views_nonnegative check (views_count >= 0)
);

create index stories_active_created_idx
  on public.stories (expires_at, created_at desc);

create index stories_author_active_idx
  on public.stories (author_id, expires_at, created_at desc);

create table public.story_views (
  story_id uuid not null references public.stories (id) on delete cascade,
  viewer_id uuid not null references public.profiles (id) on delete cascade,
  viewed_at timestamptz not null default now(),
  primary key (story_id, viewer_id)
);

create index story_views_viewer_recent_idx
  on public.story_views (viewer_id, viewed_at desc);

create table public.user_blocks (
  blocker_id uuid not null references public.profiles (id) on delete cascade,
  blocked_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  constraint user_blocks_no_self_block check (blocker_id <> blocked_id)
);

create table public.content_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles (id) on delete cascade,
  target_type text not null,
  target_id uuid not null,
  reason text not null,
  details text not null default '',
  created_at timestamptz not null default now(),
  constraint content_reports_target_allowed
    check (target_type in ('post', 'profile', 'comment', 'story')),
  constraint content_reports_reason_allowed
    check (reason in ('spam', 'harassment', 'hate', 'misinformation', 'copyright', 'other')),
  constraint content_reports_details_length check (char_length(details) <= 1000)
);

create index content_reports_recent_idx
  on public.content_reports (created_at desc);

-- Enforce immutable identities when a private-account follow request is accepted.
create or replace function public.prevent_follow_identity_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.follower_id <> old.follower_id or new.following_id <> old.following_id then
    raise exception 'Follow identities cannot be changed';
  end if;
  return new;
end;
$$;

revoke all on function public.prevent_follow_identity_change() from public, anon, authenticated;

create trigger follows_identity_immutable
  before update on public.follows
  for each row execute function public.prevent_follow_identity_change();

-- These trigger-only counter functions are not callable from the client roles.
create or replace function public.update_post_like_count()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_post_id uuid;
  delta integer;
begin
  target_post_id := coalesce(new.post_id, old.post_id);
  delta := case when tg_op = 'INSERT' then 1 else -1 end;
  update public.posts
    set likes_count = greatest(0, likes_count + delta)
    where id = target_post_id;
  return coalesce(new, old);
end;
$$;

create or replace function public.update_post_comment_count()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_post_id uuid;
  delta integer;
begin
  target_post_id := coalesce(new.post_id, old.post_id);
  delta := case when tg_op = 'INSERT' then 1 else -1 end;
  update public.posts
    set comments_count = greatest(0, comments_count + delta)
    where id = target_post_id;
  return coalesce(new, old);
end;
$$;

create or replace function public.update_post_repost_count()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_post_id uuid;
  delta integer;
begin
  target_post_id := coalesce(new.post_id, old.post_id);
  delta := case when tg_op = 'INSERT' then 1 else -1 end;
  update public.posts
    set reposts_count = greatest(0, reposts_count + delta)
    where id = target_post_id;
  return coalesce(new, old);
end;
$$;

create or replace function public.update_story_view_count()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_story_id uuid;
begin
  target_story_id := new.story_id;
  update public.stories
    set views_count = views_count + 1
    where id = target_story_id;
  return new;
end;
$$;

revoke all on function public.update_post_like_count() from public, anon, authenticated;
revoke all on function public.update_post_comment_count() from public, anon, authenticated;
revoke all on function public.update_post_repost_count() from public, anon, authenticated;
revoke all on function public.update_story_view_count() from public, anon, authenticated;

create trigger post_likes_update_count
  after insert or delete on public.post_likes
  for each row execute function public.update_post_like_count();

create trigger post_comments_update_count
  after insert or delete on public.post_comments
  for each row execute function public.update_post_comment_count();

create trigger post_reposts_update_count
  after insert or delete on public.post_reposts
  for each row execute function public.update_post_repost_count();

create trigger story_views_update_count
  after insert on public.story_views
  for each row execute function public.update_story_view_count();

-- Follow graph policies.
alter table public.follows enable row level security;
revoke all on table public.follows from anon, authenticated;
grant select on table public.follows to anon, authenticated;
grant insert, update, delete on table public.follows to authenticated;

create policy "Users can read follow relationships involving them"
  on public.follows for select to authenticated
  using (follower_id = (select auth.uid()) or following_id = (select auth.uid()));

create policy "Users can follow accounts"
  on public.follows for insert to authenticated
  with check (
    follower_id = (select auth.uid())
    and follower_id <> following_id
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

create policy "Private account owners can accept follow requests"
  on public.follows for update to authenticated
  using (following_id = (select auth.uid()) and status = 'pending')
  with check (following_id = (select auth.uid()) and status = 'accepted');

create policy "Either side can remove a follow relationship"
  on public.follows for delete to authenticated
  using (
    follower_id = (select auth.uid())
    or following_id = (select auth.uid())
  );

-- Replace the broad post read policy with public/private + block-aware access.
drop policy if exists "Published posts are publicly readable" on public.posts;
create policy "Visible posts are readable"
  on public.posts for select to anon, authenticated
  using (
    not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = (select auth.uid()) and b.blocked_id = author_id)
         or (b.blocker_id = author_id and b.blocked_id = (select auth.uid()))
    )
    and exists (
      select 1 from public.profiles p
      where p.id = author_id
        and (
          author_id = (select auth.uid())
          or (
            p.is_private = false
            and visibility = 'public'
          )
          or exists (
            select 1 from public.follows f
            where f.follower_id = (select auth.uid())
              and f.following_id = author_id
              and f.status = 'accepted'
          )
        )
    )
  );

-- Engagement and media access inherits the parent post's visibility policy.
alter table public.post_media enable row level security;
revoke all on table public.post_media from anon, authenticated;
grant select on table public.post_media to anon, authenticated;
grant insert, delete on table public.post_media to authenticated;

create policy "Media follows parent post visibility"
  on public.post_media for select to anon, authenticated
  using (
    exists (select 1 from public.posts p where p.id = post_id)
  );

create policy "Authors can attach media to their posts"
  on public.post_media for insert to authenticated
  with check (
    exists (
      select 1 from public.posts p
      where p.id = post_id and p.author_id = (select auth.uid())
    )
  );

create policy "Authors can remove media from their posts"
  on public.post_media for delete to authenticated
  using (
    exists (
      select 1 from public.posts p
      where p.id = post_id and p.author_id = (select auth.uid())
    )
  );

alter table public.post_likes enable row level security;
revoke all on table public.post_likes from anon, authenticated;
grant select, insert, delete on table public.post_likes to authenticated;

create policy "Likes are visible with their post"
  on public.post_likes for select to authenticated
  using (exists (select 1 from public.posts p where p.id = post_id));

create policy "Users can like visible posts"
  on public.post_likes for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (select 1 from public.posts p where p.id = post_id)
  );

create policy "Users can remove their own likes"
  on public.post_likes for delete to authenticated
  using (user_id = (select auth.uid()));

alter table public.post_comments enable row level security;
revoke all on table public.post_comments from anon, authenticated;
grant select, insert, update, delete on table public.post_comments to authenticated;

create policy "Comments are visible with their post"
  on public.post_comments for select to authenticated
  using (exists (select 1 from public.posts p where p.id = post_id));

create policy "Users can comment on visible posts"
  on public.post_comments for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and exists (select 1 from public.posts p where p.id = post_id)
  );

create policy "Authors can edit their own comments"
  on public.post_comments for update to authenticated
  using (author_id = (select auth.uid()))
  with check (author_id = (select auth.uid()));

create policy "Comment authors or post authors can delete comments"
  on public.post_comments for delete to authenticated
  using (
    author_id = (select auth.uid())
    or exists (
      select 1 from public.posts p
      where p.id = post_id and p.author_id = (select auth.uid())
    )
  );

alter table public.post_saves enable row level security;
revoke all on table public.post_saves from anon, authenticated;
grant select, insert, delete on table public.post_saves to authenticated;

create policy "Users can read their own saved posts"
  on public.post_saves for select to authenticated
  using (user_id = (select auth.uid()));

create policy "Users can save visible posts"
  on public.post_saves for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (select 1 from public.posts p where p.id = post_id)
  );

create policy "Users can unsave their own posts"
  on public.post_saves for delete to authenticated
  using (user_id = (select auth.uid()));

alter table public.post_reposts enable row level security;
revoke all on table public.post_reposts from anon, authenticated;
grant select, insert, delete on table public.post_reposts to authenticated;

create policy "Reposts are visible with their post"
  on public.post_reposts for select to authenticated
  using (exists (select 1 from public.posts p where p.id = post_id));

create policy "Users can repost visible posts"
  on public.post_reposts for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (select 1 from public.posts p where p.id = post_id)
  );

create policy "Users can remove their own reposts"
  on public.post_reposts for delete to authenticated
  using (user_id = (select auth.uid()));

-- 24-hour stories. Story-view rows are private to the viewer and story owner.
alter table public.stories enable row level security;
revoke all on table public.stories from anon, authenticated;
grant select, delete on table public.stories to authenticated;
revoke insert on table public.stories from authenticated;
grant insert (author_id, storage_path, media_type, caption)
  on table public.stories to authenticated;

create policy "Active stories are visible to the author and allowed audience"
  on public.stories for select to authenticated
  using (
    expires_at > now()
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
      )
      or exists (
        select 1 from public.follows f
        where f.follower_id = (select auth.uid())
          and f.following_id = author_id
          and f.status = 'accepted'
      )
    )
  );

create policy "Users can publish their own stories"
  on public.stories for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and expires_at > now()
    and expires_at <= created_at + interval '24 hours'
    and (storage.foldername(storage_path))[1] = (select auth.uid())::text
    and exists (
      select 1 from storage.objects o
      where o.bucket_id = 'hellodev-media'
        and o.name = storage_path
        and o.owner_id = (select auth.uid())::text
    )
  );

create policy "Users can remove their own stories"
  on public.stories for delete to authenticated
  using (author_id = (select auth.uid()));

alter table public.story_views enable row level security;
revoke all on table public.story_views from anon, authenticated;
grant select on table public.story_views to authenticated;
revoke insert on table public.story_views from authenticated;
grant insert (story_id, viewer_id) on table public.story_views to authenticated;

create policy "Story views are visible to viewer and story owner"
  on public.story_views for select to authenticated
  using (
    viewer_id = (select auth.uid())
    or exists (
      select 1 from public.stories s
      where s.id = story_id and s.author_id = (select auth.uid())
    )
  );

create policy "Users can mark an accessible story as viewed"
  on public.story_views for insert to authenticated
  with check (
    viewer_id = (select auth.uid())
    and exists (
      select 1 from public.stories s
      where s.id = story_id and s.expires_at > now()
    )
  );

-- Safety controls.
alter table public.user_blocks enable row level security;
revoke all on table public.user_blocks from anon, authenticated;
grant select on table public.user_blocks to anon, authenticated;
grant insert, delete on table public.user_blocks to authenticated;

create policy "Users can inspect blocks involving themselves"
  on public.user_blocks for select to authenticated
  using (blocker_id = (select auth.uid()) or blocked_id = (select auth.uid()));

create policy "Users can block another account"
  on public.user_blocks for insert to authenticated
  with check (blocker_id = (select auth.uid()) and blocker_id <> blocked_id);

create policy "Users can unblock accounts they blocked"
  on public.user_blocks for delete to authenticated
  using (blocker_id = (select auth.uid()));

alter table public.content_reports enable row level security;
revoke all on table public.content_reports from anon, authenticated;
grant insert on table public.content_reports to authenticated;

create policy "Users can submit reports"
  on public.content_reports for insert to authenticated
  with check (reporter_id = (select auth.uid()));

-- Private media bucket. Storage object paths always begin with the auth user id.
insert into storage.buckets (
  id, name, public, file_size_limit, allowed_mime_types
)
values (
  'hellodev-media',
  'hellodev-media',
  false,
  104857600,
  array[
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/gif',
    'video/mp4',
    'video/quicktime',
    'video/webm'
  ]::text[]
)
on conflict (id) do update
set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create policy "Owners can upload to their media folder"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'hellodev-media'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy "Owners and visible content can read media"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'hellodev-media'
    and (
      owner_id = (select auth.uid())::text
      or exists (
        select 1
        from public.post_media pm
        where pm.storage_path = name
      )
      or exists (
        select 1
        from public.stories s
        where s.storage_path = name
      )
    )
  );

create policy "Owners can delete their media"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'hellodev-media'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- Realtime is only enabled for rows that clients actively subscribe to.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'stories'
    ) then
      execute 'alter publication supabase_realtime add table public.stories';
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'post_likes'
    ) then
      execute 'alter publication supabase_realtime add table public.post_likes';
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'post_comments'
    ) then
      execute 'alter publication supabase_realtime add table public.post_comments';
    end if;
  end if;
end;
$$;

commit;
