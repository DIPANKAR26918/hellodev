create index if not exists feed_engagement_user_recent_idx
  on public.feed_engagement_events (user_id, created_at desc);

create index if not exists feed_engagement_post_recent_idx
  on public.feed_engagement_events (post_id, created_at desc);
