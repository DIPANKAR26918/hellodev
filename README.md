# HelloDev

HelloDev is a social platform for developers to share the work behind what they build: project updates, short demos, code walkthroughs, learning moments and conversations with other builders.

## Product experience

- **Home:** the default signed-in destination, with a circular Stories rail, For You / Following feeds, a Reels spotlight and the developer update stream.
- **Stories:** image or video updates that leave the active story rail after 24 hours, with a full-screen viewer and viewed state.
- **Reels:** full-screen vertical video playback with real like, comment, repost, save and follow actions.
- **Posts:** text or multi-image updates with project context and public engagement.
- **Build:** the builder workspace for collaborative projects, help requests and code reviews, weekly dev missions, developer discovery, and contribution reputation.
- **Explore topics:** choose technologies and interests for the existing For You feed at `/explore/topics`.
- **Create:** one composer for posts, reels and stories.
- **Inbox:** direct and group conversations, creator search, realtime text messages and unread state.
- **Activity:** notifications for follow requests, follows, likes, comments, reposts and new messages.

The interaction model is builder-first: developers can move from sharing work to finding teammates, solving real problems, submitting builds, and earning contribution recognition. Stories, Reels, messaging, and the social stream remain supporting surfaces rather than the product's only purpose.

## Technology

- Flutter 3.41.9 / Dart 3.11.5+
- Riverpod and GoRouter
- Supabase Auth, Postgres, Row Level Security, Realtime and private Storage
- Lato bundled locally for consistent typography
- image_picker for local media selection
- video_player for feed, stories and reels playback
- tusc for resumable uploads for larger media

## Run locally

```powershell
flutter pub get
flutter run
```

The HelloDev Supabase URL and publishable key are client configuration values. Override them for another environment with:

```powershell
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

Never place a Supabase secret or service-role key in Flutter code, build arguments, or the repository. Database security is enforced by grants and Row Level Security.

## Authentication

Email/password sign-in, sign-up, password recovery, persistent sessions and the signed-in redirect to Home are implemented. Add these callback URLs in Supabase Authentication → URL Configuration:

- `io.hellodev.app://login-callback/`
- `io.hellodev.app://login-callback/reset-password`

Configure a production SMTP provider before broad onboarding. Supabase's built-in email sender is rate-limited.

## GitHub integration

Developers can link a GitHub identity from Profile → Edit profile → Connect GitHub & import repositories. HelloDev reads the linked identity's public username, then loads repositories owned by that username from GitHub's public API. Repository details are used to prefill a Builder Space project form; the developer reviews and publishes the project.

This integration only reads public repositories. It does not request the GitHub `repo` scope, access private repositories, store GitHub access tokens, or sync source code. Supabase Authentication → Settings must have Manual Linking enabled for users who are adding GitHub to an existing HelloDev account. The GitHub OAuth app must use the callback URL shown in Supabase Authentication → Providers → GitHub, and the app's existing mobile and web redirect URLs must be allowed in Supabase Authentication → URL Configuration.


## Developer Phase B

- **Developer discovery:** search public developer profiles by username, bio, technologies, collaboration roles, verification status and availability. Private profiles and accounts blocked in either direction are excluded from directory results.
- **Collaboration matching:** public projects can rank potential teammates using the overlap between the project's technology stack / requested roles and each developer's declared skills / roles. The score is an explainable heuristic, not an AI claim.
- **Developer verification:** users can submit public work evidence for review. A badge is shown only after a trusted reviewer inserts an approved record into `verified_developer_badges`; users cannot grant themselves a badge. Requests are stored separately in `developer_verification_requests`.
- **Developer portfolio:** developers can curate repository and live-demo links, summaries and technologies on their profile, separate from the social post feed.
- **Pair programming and live coding:** the Builder Space Sessions tab creates public live rooms with a version-checked shared code document and realtime discussion. Code updates use an optimistic version number so simultaneous edits do not silently overwrite each other.

The coding rooms provide shared text/code and discussion. They do not broadcast camera, microphone or desktop screen video; adding WebRTC streaming requires a separate media provider and its project credentials. Verification approval remains a manual trust-and-safety operation and must not be automated from a user-submitted URL alone.

## Social data and security

The social migrations introduce follows (including private-account requests), media metadata, likes, comments, saves, reposts, 24-hour stories, story views, blocks, content reports, conversations, group membership, messages and activity notifications.

All exposed social tables use Row Level Security. Post and story visibility checks account privacy, accepted follows and blocks. Likes, comments and reposts inherit post visibility. Saves and story-view history are private to the account. Conversations and messages require membership. Notifications are visible only to their recipient. Media is stored in a private bucket and clients use short-lived signed viewing URLs.

The migrations are versioned in `supabase/migrations`. They must be reviewed and applied to the connected Supabase project before the corresponding screens can read/write their schema. Builder workspace v1 requires `20261220120000_builder_workspace_core.sql` followed by `20261220123000_builder_join_request_reapply.sql`, and `20261220130000_project_activity_resources.sql`. They are intentionally not applied automatically by CI.

## Current scope and next milestones

The current platform includes Home, Stories, posts, Reels, the Builder workspace, public/private follows, direct/group messaging, activity notifications, Creator Studio, scheduled drafts, Reel trimming and timed subtitles. Builder workspace v1 adds collaborative project spaces with build logs, team discussions, shared resources, join requests and shared tasks; a debug/code-review help desk with accepted solutions; mission submissions; and a contribution leaderboard. Trust & Safety v1 adds user mute and keyword controls, comment permissions, report status, moderator-only report/appeal queues, timed restrictions and an audit log.

Age-aware defaults, provider-level authentication bans and advanced abuse detection remain future work. Recommendation Quality v1 now adds topic follows, Not interested suppression, persistent chronological feed controls, a transparent balanced ranking heuristic and a measured chronological holdout. It is not presented as machine learning.

## Quality checks

```powershell
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze --fatal-infos
flutter test --reporter expanded
flutter build apk --debug
flutter build web --release
```

Android and Web builds run in CI. iOS builds require macOS and Xcode.
