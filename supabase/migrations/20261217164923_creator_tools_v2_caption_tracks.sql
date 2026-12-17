-- Creator Tools v2: persist validated, time-coded subtitle cues with Reel media.
-- Existing media rows receive an empty track; no user content is rewritten.

CREATE OR REPLACE FUNCTION app_private.is_valid_caption_tracks(p_tracks jsonb)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE
SET search_path TO ''
AS $function$
DECLARE
  v_cue jsonb;
  v_start numeric;
  v_end numeric;
  v_previous_end numeric := -1;
BEGIN
  IF p_tracks IS NULL
     OR pg_catalog.jsonb_typeof(p_tracks) <> 'array'
     OR pg_catalog.jsonb_array_length(p_tracks) > 250 THEN
    RETURN false;
  END IF;

  FOR v_cue IN
    SELECT value
    FROM pg_catalog.jsonb_array_elements(p_tracks) AS cue_rows(value)
  LOOP
    IF pg_catalog.jsonb_typeof(v_cue) <> 'object'
       OR pg_catalog.jsonb_typeof(v_cue->'start_ms') <> 'number'
       OR pg_catalog.jsonb_typeof(v_cue->'end_ms') <> 'number'
       OR pg_catalog.jsonb_typeof(v_cue->'text') <> 'string' THEN
      RETURN false;
    END IF;

    BEGIN
      v_start := (v_cue->>'start_ms')::numeric;
      v_end := (v_cue->>'end_ms')::numeric;
    EXCEPTION WHEN OTHERS THEN
      RETURN false;
    END;

    IF v_start < 0
       OR v_end <= v_start
       OR pg_catalog.trunc(v_start) <> v_start
       OR pg_catalog.trunc(v_end) <> v_end
       OR v_start < v_previous_end
       OR pg_catalog.char_length(pg_catalog.btrim(v_cue->>'text')) = 0
       OR pg_catalog.char_length(v_cue->>'text') > 300 THEN
      RETURN false;
    END IF;

    v_previous_end := v_end;
  END LOOP;

  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION app_private.is_valid_caption_tracks(jsonb)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT USAGE ON SCHEMA app_private TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION app_private.is_valid_caption_tracks(jsonb)
  TO authenticated, service_role;

ALTER TABLE public.post_media
  ADD COLUMN caption_tracks jsonb NOT NULL DEFAULT '[]'::jsonb;

ALTER TABLE public.post_media
  ADD CONSTRAINT post_media_caption_tracks_valid
    CHECK (app_private.is_valid_caption_tracks(caption_tracks)),
  ADD CONSTRAINT post_media_caption_tracks_video_only
    CHECK (media_type = 'video' OR caption_tracks = '[]'::jsonb);

CREATE OR REPLACE FUNCTION app_private.publish_creator_draft(p_draft_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_user_id uuid := (SELECT auth.uid());
  v_draft public.creator_drafts%rowtype;
  v_post_id uuid;
  v_media jsonb;
  v_valid_topics integer;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Sign in before publishing a draft.';
  END IF;

  SELECT *
    INTO v_draft
  FROM public.creator_drafts
  WHERE id = p_draft_id
    AND author_id = v_user_id
    AND status IN ('draft', 'scheduled', 'failed')
    AND published_post_id IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'This draft is unavailable or has already been published.';
  END IF;

  IF pg_catalog.char_length(pg_catalog.btrim(v_draft.body)) = 0 THEN
    RAISE EXCEPTION 'Add a caption before publishing this draft.';
  END IF;

  IF v_draft.post_format = 'reel'
     AND (
       pg_catalog.jsonb_array_length(v_draft.media) <> 1
       OR v_draft.media->0->>'media_type' <> 'video'
     ) THEN
    RAISE EXCEPTION 'A Reel must contain exactly one video.';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.jsonb_array_elements(v_draft.media) AS media_item(value)
    WHERE pg_catalog.split_part(
            pg_catalog.coalesce(value->>'storage_path', ''), '/', 1
          ) <> v_user_id::text
       OR pg_catalog.split_part(
            pg_catalog.coalesce(value->>'storage_path', ''), '/', 2
          ) <> 'creator-drafts'
       OR (
         pg_catalog.nullif(value->>'thumbnail_path', '') IS NOT NULL
         AND (
           pg_catalog.split_part(value->>'thumbnail_path', '/', 1) <> v_user_id::text
           OR pg_catalog.split_part(value->>'thumbnail_path', '/', 2) <> 'creator-drafts'
         )
       )
       OR NOT app_private.is_valid_caption_tracks(
            pg_catalog.coalesce(value->'caption_tracks', '[]'::jsonb)
          )
       OR (
         value->>'media_type' <> 'video'
         AND pg_catalog.coalesce(value->'caption_tracks', '[]'::jsonb) <> '[]'::jsonb
       )
  ) THEN
    RAISE EXCEPTION 'This draft contains invalid media metadata or a media path that does not belong to your account.';
  END IF;

  SELECT count(*)::integer
    INTO v_valid_topics
  FROM public.creator_topics t
  WHERE t.slug = ANY(v_draft.topic_slugs)
    AND t.is_active = true;

  IF v_valid_topics <> pg_catalog.cardinality(v_draft.topic_slugs) THEN
    RAISE EXCEPTION 'One or more selected topics are no longer available.';
  END IF;

  INSERT INTO public.posts (
    author_id, post_type, post_format, title, body, repository_url,
    project_url, tech_stack, visibility
  )
  VALUES (
    v_user_id, v_draft.post_type, v_draft.post_format, v_draft.title,
    pg_catalog.btrim(v_draft.body), v_draft.repository_url, v_draft.project_url,
    v_draft.tech_stack, v_draft.visibility
  )
  RETURNING id INTO v_post_id;

  FOR v_media IN
    SELECT value FROM pg_catalog.jsonb_array_elements(v_draft.media) AS item(value)
  LOOP
    INSERT INTO public.post_media (
      post_id, storage_path, media_type, thumbnail_path,
      alt_text, transcript, caption_tracks, sort_order
    )
    VALUES (
      v_post_id,
      v_media->>'storage_path',
      v_media->>'media_type',
      pg_catalog.nullif(v_media->>'thumbnail_path', ''),
      pg_catalog.nullif(pg_catalog.btrim(v_media->>'alt_text'), ''),
      pg_catalog.nullif(pg_catalog.btrim(v_media->>'transcript'), ''),
      pg_catalog.coalesce(v_media->'caption_tracks', '[]'::jsonb),
      pg_catalog.coalesce((v_media->>'sort_order')::integer, 0)
    );
  END LOOP;

  INSERT INTO public.post_topic_tags (post_id, topic_id)
  SELECT v_post_id, t.id
  FROM public.creator_topics t
  WHERE t.slug = ANY(v_draft.topic_slugs)
    AND t.is_active = true
  ON CONFLICT DO NOTHING;

  UPDATE public.creator_drafts
  SET status = 'published',
      scheduled_at = NULL,
      published_post_id = v_post_id,
      last_error = NULL,
      updated_at = now()
  WHERE id = v_draft.id
    AND author_id = v_user_id;

  RETURN v_post_id;
END;
$function$;

REVOKE ALL ON FUNCTION app_private.publish_creator_draft(uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION app_private.publish_creator_draft(uuid)
  TO authenticated, service_role;
