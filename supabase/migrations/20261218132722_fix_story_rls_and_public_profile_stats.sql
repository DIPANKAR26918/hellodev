
begin;

-- Do not query storage.objects directly from the Story INSERT policy.
-- Its SELECT policy checks stories, which re-enters this table's RLS policy
-- and causes SQLSTATE 42P17 (infinite recursion).
create or replace function app_private.owns_hellodev_story_media(
  p_storage_path text
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    (select auth.uid()) is not null
    and p_storage_path is not null
    and (storage.foldername(p_storage_path))[1] = (select auth.uid())::text
    and (storage.foldername(p_storage_path))[2] = 'stories'
    and exists (
      select 1
      from storage.objects o
      where o.bucket_id = 'hellodev-media'
        and o.name = p_storage_path
        and o.owner_id = (select auth.uid())::text
    );
$$;

revoke all on function app_private.owns_hellodev_story_media(text)
  from public, anon, authenticated;
grant execute on function app_private.owns_hellodev_story_media(text)
  to authenticated;

drop policy if exists "Users can publish their own stories" on public.stories;
create policy "Users can publish their own stories"
  on public.stories for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and not app_private.is_current_user_restricted('posting')
    and expires_at > now()
    and expires_at <= created_at + interval '24 hours'
    and app_private.owns_hellodev_story_media(storage_path)
  );

-- Followers/following totals are not directly queryable for arbitrary users
-- under the follows table's intentionally private RLS policy. Expose only
-- aggregate counts after checking profile visibility and block relationships.
create or replace function public.get_visible_profile_stats(
  p_profile_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_viewer_id uuid := (select auth.uid());
  v_is_private boolean;
  v_moderation_hidden_at timestamptz;
  v_can_view_private boolean := false;
begin
  if v_viewer_id is null then
    raise exception 'Sign in to view profile statistics.';
  end if;

  select p.is_private, p.moderation_hidden_at
    into v_is_private, v_moderation_hidden_at
  from public.profiles p
  where p.id = p_profile_id;

  if not found or v_moderation_hidden_at is not null then
    raise exception 'This profile is unavailable.';
  end if;

  if exists (
    select 1
    from public.user_blocks b
    where (b.blocker_id = v_viewer_id and b.blocked_id = p_profile_id)
       or (b.blocker_id = p_profile_id and b.blocked_id = v_viewer_id)
  ) then
    raise exception 'This profile is unavailable.';
  end if;

  v_can_view_private :=
    v_viewer_id = p_profile_id
    or exists (
      select 1
      from public.follows f
      where f.follower_id = v_viewer_id
        and f.following_id = p_profile_id
        and f.status = 'accepted'
    );

  if v_is_private and not v_can_view_private then
    raise exception 'Follow this private account to view its activity.';
  end if;

  return jsonb_build_object(
    'posts', (
      select count(*)
      from public.posts p
      where p.author_id = p_profile_id
        and p.moderation_hidden_at is null
        and (
          v_viewer_id = p_profile_id
          or p.visibility = 'public'
          or v_can_view_private
        )
    ),
    'followers', (
      select count(*)
      from public.follows f
      where f.following_id = p_profile_id
        and f.status = 'accepted'
    ),
    'following', (
      select count(*)
      from public.follows f
      where f.follower_id = p_profile_id
        and f.status = 'accepted'
    )
  );
end;
$$;

revoke all on function public.get_visible_profile_stats(uuid)
  from public, anon;
grant execute on function public.get_visible_profile_stats(uuid)
  to authenticated;

commit;
;
