
begin;

-- Keep the SECURITY DEFINER implementation in the private schema. The public
-- RPC remains SECURITY INVOKER and only delegates after an authenticated
-- caller reaches it through PostgREST.
create or replace function app_private.get_visible_profile_stats(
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

revoke all on function app_private.get_visible_profile_stats(uuid)
  from public, anon, authenticated;
grant execute on function app_private.get_visible_profile_stats(uuid)
  to authenticated;

create or replace function public.get_visible_profile_stats(
  p_profile_id uuid
)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select app_private.get_visible_profile_stats(p_profile_id);
$$;

revoke all on function public.get_visible_profile_stats(uuid)
  from public, anon;
grant execute on function public.get_visible_profile_stats(uuid)
  to authenticated;

commit;
;
