begin;

alter table public.posts
  add column if not exists comments_enabled boolean not null default true;

-- Post authors can change the comment setting, but cannot write engagement
-- counters or other server-maintained fields.
grant update (comments_enabled) on table public.posts to authenticated;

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
        and p.comments_enabled = true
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

commit;
