# Trust & Safety v1

Trust & Safety v1 adds the first enforceable moderation workflow to HelloDev.

## User controls

- Private-by-default for newly created profiles. Existing profile privacy choices are preserved.
- Comment permissions can be set to everyone, accepted followers, or nobody.
- Mute and unblock controls are available from account safety settings. Muted accounts do not appear in the viewer's feed, Reels, Stories or comments.
- Muted keywords are applied by database visibility policies to post titles/bodies, Story captions and comments.
- Users can view the status of reports they submitted.
- Users with an active restriction can request an appeal from Safety Center.

## Moderation workflow

- Reports are rate-limited per reporter and include an allowed target/reason taxonomy.
- The review queue groups report volume by target and raises priority when multiple distinct users report the same item.
- Moderators may dismiss a report, hide a post/profile/comment/Story/message, or apply a timed posting, commenting, messaging or account restriction.
- Appeals have a separate queue. Accepting an appeal lifts the associated restriction.
- Every review decision is recorded in a private moderation audit log.
- Moderation queue and review RPCs check the moderator role inside the database. A signed-in client cannot grant itself moderator access.

## Assigning moderators

Moderator membership is deliberately not self-service. A project owner must grant access through the Supabase SQL editor after verifying the person's Auth user UUID:

```sql
insert into app_private.trust_moderators (user_id, role, granted_by)
values (
  'AUTH-USER-UUID-HERE',
  'admin',
  'PROJECT-OWNER-AUTH-UUID-HERE'
)
on conflict (user_id) do update
set role = excluded.role, is_active = true, granted_by = excluded.granted_by;
```

To revoke access:

```sql
update app_private.trust_moderators
set is_active = false
where user_id = 'AUTH-USER-UUID-HERE';
```

Do not expose this table or moderator-management capability to the Flutter client. Keep the number of moderators small and assign roles manually.

## Database security

- The moderator list, account restrictions and audit log live in the unexposed `app_private` schema.
- Public user controls have RLS enabled and row ownership checks.
- Reports are insertable by authenticated users and readable only by the reporter or an active moderator.
- Moderation RPCs perform server-side role checks before reading the queue or changing content/account state.
- Restriction checks are enforced in database policies; hiding/removing content is not a client-only visual state.
- Blocking also removes both directions of follow relationship and existing chat sending checks continue to prevent blocked participants from messaging.

## Boundaries and follow-up

- A new profile defaults to private; existing profiles are not silently changed.
- Age-specific defaults are not claimed as complete. The current profile schema has no verified date-of-birth or age-assurance workflow. Add age-aware rules only alongside an appropriate privacy-conscious age/guardian process.
- Abuse detection in this milestone is rules-based: per-user report rate limits and report-volume prioritization. It is not an ML classifier.
- Account restrictions prevent relevant actions and account-level restrictions hide the affected profile/content from other users. This does not replace a provider-level authentication ban.
- Safety actions require human review. Reports do not automatically remove content or suspend an account.
