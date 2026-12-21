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
