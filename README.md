# HelloDev

HelloDev is a social platform for developers to share the work behind what they build: project updates, short demos, code walkthroughs, learning moments and conversations with other builders.

## Product experience

- **Home:** the default signed-in destination, with a circular Stories rail, For You / Following feeds, a Reels spotlight and the developer update stream.
- **Stories:** image or video updates that leave the active story rail after 24 hours, with a full-screen viewer and viewed state.
- **Reels:** full-screen vertical video playback with real like, comment, repost, save and follow actions.
- **Posts:** text or multi-image updates with project context and public engagement.
- **Explore:** search creator accounts and follow public or private profiles.
- **Create:** one composer for posts, reels and stories.
- **Inbox:** direct and group conversations, creator search, realtime text messages and unread state.
- **Activity:** notifications for follow requests, follows, likes, comments, reposts and new messages.

The interaction model takes useful ideas from social products and adapts them to developer content. It does not copy another product's branding or claim to implement every feature of Instagram.

## Technology

- Flutter 3.41.9 / Dart 3.11.5+
- Riverpod and GoRouter
- Supabase Auth, Postgres, Row Level Security, Realtime and private Storage
- Rust/Axum/Tokio social-content engine for feed orchestration, ranking, Stories retrieval and creator search (opt-in until deployed)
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

## Rust social-content engine

The Rust service lives in `backend/hellodev-engine`. It forwards each signed-in user's Supabase access token to Supabase Auth/PostgREST/Storage, so database Row Level Security continues to enforce the same visibility rules. It uses only the publishable key; no service-role key is required or accepted.

The service owns the authenticated Home/Following/Latest/For You/Reels read and ranking pipeline, Stories retrieval/publishing/view tracking, media URL signing, creator search, feed preferences and feedback, post metadata publishing, comments, likes/saves/reposts, follow/topic actions and feed delivery telemetry. Flutter still transfers selected media files to private Supabase Storage and passes the resulting user-owned paths to Rust for metadata publishing.

### Deploy a public backend for phones and demos

The Rust engine must run at a public HTTPS address for the app to keep working when the phone leaves your development computer or Wi-Fi network. A local `cargo run` process is only a development server; an APK configured with `localhost`, `127.0.0.1` or Android-emulator-only `10.0.2.2` cannot use your laptop's backend from a café.

This repository includes a Render Blueprint at `render.yaml`:

1. Sign in to Render and choose **New → Blueprint**.
2. Connect `DIPANKAR26918/hellodev` and select the `main` branch. Render reads the root `render.yaml`.
3. When prompted, enter the existing HelloDev Supabase project URL and its **publishable** key. Do not enter an `sb_secret_` or service-role key.
4. Deploy the Blueprint. In the Render service dashboard, copy the generated HTTPS service URL.
5. Open `https://YOUR_SERVICE.onrender.com/health`. It should return JSON containing `"ok": true`.
6. Run or build Flutter with that HTTPS URL:

```powershell
flutter run --dart-define=HELLODEV_ENGINE_URL=https://YOUR_SERVICE.onrender.com
flutter build apk --release --dart-define=HELLODEV_ENGINE_URL=https://YOUR_SERVICE.onrender.com
```

Install the newly built APK on the phone. The service URL is compiled into the app; changing the Render URL means rebuilding the app. Never ship an APK configured with a local development URL.

The Blueprint uses Render's Free web-service plan for a no-cost demo deployment. Free services spin down after 15 minutes without traffic and can take about a minute to start again, so open the `/health` URL shortly before a demo. Free instances are for testing/hobby use, not a dependable production launch. Use an always-on paid service for a production app or a demo where cold starts are unacceptable.

For local development, see `backend/hellodev-engine/README.md` for the correct URL for an Android emulator, a physical phone, or Flutter Web.

### Video and media boundary

Flutter remains responsible for screens, gestures, video-player lifecycle, native platform playback, media picking and upload progress. Rust is not a codec. Flutter uploads selected media directly to the existing private Supabase Storage bucket; Rust receives the authenticated user's bucket-relative object paths and publishes the related metadata. FFmpeg-based HLS transcoding, thumbnails and CDN packaging are a separate media-worker rollout; this service does not claim those are already live.

## Authentication

Email/password sign-in, sign-up, password recovery, persistent sessions and the signed-in redirect to Home are implemented. Add these callback URLs in Supabase Authentication → URL Configuration:

- `io.hellodev.app://login-callback/`
- `io.hellodev.app://login-callback/reset-password`

Configure a production SMTP provider before broad onboarding. Supabase's built-in email sender is rate-limited.

## Social data and security

The social migrations introduce follows (including private-account requests), media metadata, likes, comments, saves, reposts, 24-hour stories, story views, blocks, content reports, conversations, group membership, messages and activity notifications.

All exposed social tables use Row Level Security. Post and story visibility checks account privacy, accepted follows and blocks. Likes, comments and reposts inherit post visibility. Saves and story-view history are private to the account. Conversations and messages require membership. Notifications are visible only to their recipient. Media is stored in a private bucket and clients use short-lived signed viewing URLs.

The migrations are versioned in `supabase/migrations`. They must be reviewed and applied to the connected Supabase project before the new social screens can read/write their schema. They are intentionally not applied automatically by CI.

## Current scope and next milestones

The current platform includes Home, Stories, posts, Reels, Explore, public/private follows, direct/group messaging, activity notifications, Creator Studio, scheduled drafts, Reel trimming and timed subtitles. Trust & Safety v1 adds user mute and keyword controls, comment permissions, report status, moderator-only report/appeal queues, timed restrictions and an audit log.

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
