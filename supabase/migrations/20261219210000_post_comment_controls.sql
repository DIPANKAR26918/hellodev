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
    and exists (
      select 1
      from public.posts p
      where p.id = post_id
        and p.comments_enabled = true
    )
  );

commit;
