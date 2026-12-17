# Recommendation Quality v1

## User controls

- Follow and unfollow curated developer topics in Explore.
- Choose a persistent default feed: For You, Latest, or Following.
- Mark a post as **Not interested**. The post is then excluded from the account's feed queries, including the recommendation and chronological surfaces.
- Keep Following chronological and Latest globally chronological.

## For You ranking

The first iteration is a deterministic, explainable heuristic, not a machine-learning model. The app ranks a bounded candidate pool using these signals:

| Signal | Maximum contribution | Rationale |
| --- | ---: | --- |
| Freshness | 42 points | New developer work should remain discoverable. |
| Followed topics | 30 points | Up to 15 points for each of two matching interests. |
| Followed creator | 10 points | Give a modest boost to creators the account follows. |
| Genuine engagement | 18 points | Likes, comments and reposts contribute with capped logarithmic weight. |

A second pass applies a 14-point penalty per already-selected post from the same creator. Ties prefer more recent posts. This prevents a single active creator from dominating a short feed. Views are intentionally not used because a verified post-view event is not yet implemented.

## Experiment design

- A deterministic hash of the profile UUID assigns 15% of accounts to `chronological_control_v1`; the remaining 85% receive `balanced_v1`.
- Assignment is stable across sessions and recorded in `feed_experiment_assignments`.
- The For You tab honours the assigned variant. Latest and Following remain explicit user-selected chronological controls.
- The assignment is a first-party product experiment, not a claim of statistical significance. Evaluate outcomes only after enough real account activity accrues.

## Measurement model

- `feed_delivery_events` records a ranked item returned by a feed query, its position, score, mode and algorithm version.
- A delivery row is **not** a verified viewport impression or view. The current client does not have a reliable viewport-impression signal.
- Database triggers link likes, comments, saves, reposts and Not interested actions to the most recent matching delivery within seven days.
- Delivery and linked engagement rows older than 45 days are removed by a daily `pg_cron` job.
- Users can read only their own topic follows, feedback, feed assignment and event history. Server-side triggers write the linked engagement events.

## Security and data boundaries

All new tables live in the exposed `public` schema and have Row Level Security enabled. User-owned rows are scoped by `auth.uid()`. Experiment assignment is created by a private, trigger-only function; the Flutter client cannot choose or overwrite its variant. The only user-editable field on the assignment row is `default_feed_mode`.

No profile, post, follow or engagement data is reset by this milestone. Existing feed content remains available. The app uses only real post counters and actual follow/topic relationships; it does not generate sample activity or synthetic social proof.

## Follow-up work

- Add a genuine, privacy-conscious viewport impression signal before using impression-based metrics.
- Add larger candidate retrieval and measured ranking experiments when the platform has enough activity.
- Consider explicit feedback reasons and topic-level discovery pages after validating the current controls.
- Do not introduce collaborative filtering or embedding-based ranking until the data volume and evaluation process justify it.
