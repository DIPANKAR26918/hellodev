# Creator Tools v1

Creator Tools v1 adds a working creator workflow to HelloDev.

## Available in this phase

- Save posts and Reels as private drafts.
- Select up to five curated topics for discovery.
- Add optional titles and choose public or accepted-followers visibility.
- Add alt text to images and optional transcripts to videos.
- Select a custom still-image cover for a Reel.
- Schedule posts and Reels for a future local date/time.
- Review, edit, reschedule, unschedule, publish or delete drafts in Creator Studio.
- View actual published-post, likes, comments and repost counts plus seven-day activity.

## Scheduling behavior

A private pg_cron job checks due creator drafts every minute. The database publishes due drafts, records failures and retries at most three times. Draft ownership and publishing permission are checked again in the database.

## Not included in v1

- Timeline-based video trimming.
- Time-coded subtitle/caption tracks.
- External cross-post publishing to other social networks.

The insights page does not display views or impressions: post impression tracking is not implemented yet.
