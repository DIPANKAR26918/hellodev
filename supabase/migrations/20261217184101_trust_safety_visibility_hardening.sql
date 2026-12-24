begin;

-- Make muted-keyword filters effective for text, titles and Story captions.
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
    and not exists (
      select 1 from public.muted_keywords k
      where k.user_id = (select auth.uid())
        and strpos(
          lower(coalesce(posts.title, '') || ' ' || coalesce(posts.body, '')),
          k.keyword
        ) > 0
    )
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

drop policy if exists "Active stories are visible to the author and allowed audience" on public.stories;
create policy "Active stories are visible to the author and allowed audience"
  on public.stories for select to authenticated
  using (
    expires_at > now()
    and moderation_hidden_at is null
    and not app_private.viewer_muted_author(author_id)
    and not exists (
      select 1 from public.muted_keywords k
      where k.user_id = (select auth.uid())
        and strpos(lower(coalesce(stories.caption, '')), k.keyword) > 0
    )
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = (select auth.uid()) and b.blocked_id = author_id)
         or (b.blocker_id = author_id and b.blocked_id = (select auth.uid()))
    )
    and exists (
      select 1 from public.profiles owner_profile
      where owner_profile.id = author_id
        and owner_profile.moderation_hidden_at is null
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

-- An account-level suspension removes the account from other users' discovery
-- and feed surfaces. Lifting its final active account restriction restores it.
create or replace function app_private.sync_account_restriction_visibility()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.scope = 'account'
     and new.lifted_at is null
     and new.starts_at <= now()
     and (new.ends_at is null or new.ends_at > now()) then
    update public.profiles
      set moderation_hidden_at = coalesce(moderation_hidden_at, now()),
          moderation_hidden_by = new.created_by
      where id = new.user_id;
  elsif tg_op = 'UPDATE'
     and old.lifted_at is null
     and new.lifted_at is not null
     and new.scope = 'account'
     and not exists (
       select 1 from app_private.account_restrictions r
       where r.user_id = new.user_id
         and r.scope = 'account'
         and r.lifted_at is null
         and r.starts_at <= now()
         and (r.ends_at is null or r.ends_at > now())
         and r.id <> new.id
     ) then
    update public.profiles
      set moderation_hidden_at = null,
          moderation_hidden_by = null
      where id = new.user_id;
  end if;
  return new;
end;
$$;

revoke all on function app_private.sync_account_restriction_visibility() from public, anon, authenticated;
drop trigger if exists sync_account_restriction_visibility on app_private.account_restrictions;
create trigger sync_account_restriction_visibility
  after insert or update of lifted_at on app_private.account_restrictions
  for each row execute function app_private.sync_account_restriction_visibility();

commit;;
