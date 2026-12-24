begin;

-- The public RPC remains SECURITY INVOKER. The privileged operation lives in
-- the non-exposed app_private schema and independently verifies auth.uid().
create or replace function app_private.publish_creator_draft(p_draft_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_draft public.creator_drafts%rowtype;
  v_post_id uuid;
  v_media jsonb;
  v_valid_topics integer;
begin
  if v_user_id is null then
    raise exception 'Sign in before publishing a draft.';
  end if;

  select *
    into v_draft
  from public.creator_drafts
  where id = p_draft_id
    and author_id = v_user_id
    and status in ('draft', 'scheduled', 'failed')
    and published_post_id is null
  for update;

  if not found then
    raise exception 'This draft is unavailable or has already been published.';
  end if;

  if char_length(btrim(v_draft.body)) = 0 then
    raise exception 'Add a caption before publishing this draft.';
  end if;

  if v_draft.post_format = 'reel'
     and (
       jsonb_array_length(v_draft.media) <> 1
       or v_draft.media->0->>'media_type' <> 'video'
     ) then
    raise exception 'A Reel must contain exactly one video.';
  end if;

  if exists (
    select 1
    from jsonb_array_elements(v_draft.media) as media_item(value)
    where split_part(coalesce(value->>'storage_path', ''), '/', 1) <> v_user_id::text
       or split_part(coalesce(value->>'storage_path', ''), '/', 2) <> 'creator-drafts'
       or (
         nullif(value->>'thumbnail_path', '') is not null
         and (
           split_part(value->>'thumbnail_path', '/', 1) <> v_user_id::text
           or split_part(value->>'thumbnail_path', '/', 2) <> 'creator-drafts'
         )
       )
  ) then
    raise exception 'This draft contains a media path that does not belong to your account.';
  end if;

  select count(*)::integer
    into v_valid_topics
  from public.creator_topics t
  where t.slug = any(v_draft.topic_slugs)
    and t.is_active = true;

  if v_valid_topics <> cardinality(v_draft.topic_slugs) then
    raise exception 'One or more selected topics are no longer available.';
  end if;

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

  for v_media in
    select value from jsonb_array_elements(v_draft.media) as item(value)
  loop
    insert into public.post_media (
      post_id, storage_path, media_type, thumbnail_path,
      alt_text, transcript, sort_order
    )
    values (
      v_post_id,
      v_media->>'storage_path',
      v_media->>'media_type',
      nullif(v_media->>'thumbnail_path', ''),
      nullif(btrim(v_media->>'alt_text'), ''),
      nullif(btrim(v_media->>'transcript'), ''),
      coalesce((v_media->>'sort_order')::integer, 0)
    );
  end loop;

  insert into public.post_topic_tags (post_id, topic_id)
  select v_post_id, t.id
  from public.creator_topics t
  where t.slug = any(v_draft.topic_slugs)
    and t.is_active = true
  on conflict do nothing;

  update public.creator_drafts
  set status = 'published',
      scheduled_at = null,
      published_post_id = v_post_id,
      last_error = null,
      updated_at = now()
  where id = v_draft.id
    and author_id = v_user_id;

  return v_post_id;
end;
$$;

revoke all on function app_private.publish_creator_draft(uuid)
  from public, anon, authenticated;
grant usage on schema app_private to authenticated;
grant execute on function app_private.publish_creator_draft(uuid)
  to authenticated;

create or replace function public.publish_creator_draft(p_draft_id uuid)
returns uuid
language sql
security invoker
set search_path = ''
as $$
  select app_private.publish_creator_draft(p_draft_id);
$$;

revoke all on function public.publish_creator_draft(uuid) from public, anon;
grant execute on function public.publish_creator_draft(uuid) to authenticated;

commit;;
