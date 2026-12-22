# Live Studio media setup

Live Studio now uses LiveKit WebRTC directly inside HelloDev. It no longer sends people to Jitsi or asks them to paste a VS Code Live Share URL.

## Required server credentials

Create a LiveKit Cloud project (or use a trusted self-hosted LiveKit deployment), then set these Edge Function secrets in the HelloDev Supabase project:

- `LIVEKIT_URL`: the secure WebSocket URL shown by LiveKit, normally `wss://<your-project>.livekit.cloud`.
- `LIVEKIT_API_KEY`: the LiveKit server API key.
- `LIVEKIT_API_SECRET`: the matching server API secret.

Set them in Supabase Dashboard → Edge Functions → Secrets. Never add these values to Flutter, GitHub, `--dart-define`, or a checked-in `.env` file. The client only receives a short-lived, room-scoped JWT from `livekit-room-token`.

Deploy the function after the PR is merged:

```powershell
supabase functions deploy livekit-room-token --project-ref uokgzvzlzzcgvlpfogki
```

The function verifies the signed-in Supabase user, checks that the session is still live, and issues a 15-minute room token. Hosts may publish; viewers may subscribe but cannot publish. Room names are derived server-side from the session ID.

## How the host streams

1. Create a Live Studio session in the HelloDev mobile app. The host's camera and microphone are requested and published inside the app.
2. To show a PC screen, open the same HelloDev web app in Chrome/Edge on the PC and sign in with the same HelloDev account.
3. Open the live session from the Live Studio list. On a desktop browser, the host sees **Share PC screen**.
4. Choose **Entire screen** in the browser's native sharing picker. This streams the desktop, not just VS Code, so IntelliJ, Visual Studio, terminals, browsers and design tools can all be shown.
5. Use **Pause sharing** at any time. The screen track is unpublished; **Resume** asks the browser for screen permission again. Use **Stop sharing** in the browser's own sharing indicator as an immediate OS-level stop.

The mobile host can keep their camera on while the PC publishes the screen as a second device for the same account. The camera can also be switched off independently. Viewers watch the actual WebRTC tracks in the HelloDev room and can use the in-room discussion.

## Privacy and limitations

- The browser's native permission picker controls exactly which monitor, window or tab is captured. HelloDev cannot bypass that consent prompt.
- Pause/stop unpublishes the desktop video track; no screen recording is uploaded to Supabase Storage.
- The session controls show live/paused state and elapsed session time inside the HelloDev desktop browser tab. A separate always-on-top Windows/macOS OS widget is not part of this web-based companion; browsers do not let a normal web page draw an arbitrary floating widget over other desktop applications.
- Desktop screen capture is exposed on desktop web builds. Mobile browsers do not show the desktop capture action. Native iOS broadcast-extension and Android MediaProjection integrations are a separate platform-specific task.
- LiveKit Cloud usage limits and pricing depend on the LiveKit project plan. Configure and monitor that project separately from Supabase.

Until all three LiveKit secrets are configured, the app shows a setup message instead of opening a random external meeting website.

## Public HLS broadcast and recording storage

The three LiveKit values above enable the interactive in-app WebRTC room. The optional public HLS broadcast path is a separate service operation and also requires Supabase Storage S3 credentials. The `start-live-broadcast` Edge Function reads these values:

- `SUPABASE_STORAGE_S3_REGION`: region shown for the Supabase Storage S3 endpoint.
- `SUPABASE_STORAGE_S3_ACCESS_KEY`: an S3 access key created for the Supabase project.
- `SUPABASE_STORAGE_S3_SECRET`: the matching S3 secret. Keep it server-side.
- `SUPABASE_STORAGE_S3_ENDPOINT`: optional override; otherwise the function derives the project's S3 endpoint.
- `LIVE_BROADCAST_BUCKET`: optional; defaults to `live-broadcasts`, which is created by the live-broadcast migration.

Set secrets only in the Supabase project, never in Flutter or the repository:

```powershell
supabase secrets set --project-ref uokgzvzlzzcgvlpfogki LIVEKIT_URL="wss://YOUR_LIVEKIT_HOST" LIVEKIT_API_KEY="YOUR_API_KEY" LIVEKIT_API_SECRET="YOUR_API_SECRET" SUPABASE_STORAGE_S3_REGION="YOUR_REGION" SUPABASE_STORAGE_S3_ACCESS_KEY="YOUR_S3_ACCESS_KEY" SUPABASE_STORAGE_S3_SECRET="YOUR_S3_SECRET"
```

After setting them, deploy the media functions:

```powershell
supabase functions deploy livekit-room-token --project-ref uokgzvzlzzcgvlpfogki
supabase functions deploy start-live-broadcast --project-ref uokgzvzlzzcgvlpfogki
supabase functions deploy stop-live-broadcast --project-ref uokgzvzlzzcgvlpfogki
```

The interactive room and the HLS output are different delivery paths. A successful room-token response proves only that the WebRTC room can be joined; it does not prove that HLS egress and storage are ready.

## Scaling and operating your own media infrastructure

For a self-hosted deployment, run the LiveKit SFU as media infrastructure under your control and deploy the Egress service separately for HLS/recording. A single-node LiveKit server is suitable for development and small deployments. A distributed multi-node SFU requires Redis; each room is still hosted by one SFU node. Egress workers should be scaled separately as concurrent broadcast/recording demand grows. LiveKit's self-hosting guide recommends at least 4 CPUs and 4 GB RAM for each Egress instance, with actual capacity depending on the output profile and concurrent jobs.

A large-scale broadcast service also needs monitored bandwidth, TURN connectivity, TLS, autoscaling, Redis availability, storage lifecycle/retention policies, egress worker capacity, health checks, and operational alerts. A Flutter client and a Supabase database cannot replace this media plane. Do not describe the feature as production-scale until these services are deployed and load-tested.
