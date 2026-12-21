# HelloDev video ads

Ads are confined to the Reels surface. The feed inserts a native ad after 12–15 organic video posts, with spacing varied by the preceding post ID. No ad widgets are added to Home, chat, Build Space, profiles or the standalone feed.

## Short reels

Set the native ad unit at build time:

\`\`\`powershell
flutter build apk --release --dart-define=HELLODEV_REEL_NATIVE_AD_UNIT_ID=ca-app-pub-xxxxxxxxxxxxxxxx/xxxxxxxxxx
\`\`\`

Use Google's test unit IDs only during development. Create production placements in the AdMob account that owns the app. The feed has a debug test fallback; release builds do not show a fake production unit.

## Long videos

Videos shorter than 120 seconds are stored as reels. Videos of 120 seconds or longer are stored as long videos and remain discoverable in the Reels viewer. Only those long videos request IMA mid-roll ads.

Configure a VMAP ad tag with mid-roll cue points from the ad provider:

\`\`\`powershell
flutter build apk --release --dart-define=HELLODEV_LONG_VIDEO_MIDROLL_VMAP_URL=https://your-ad-provider.example/vmap-tag
\`\`\`

Use a VMAP tag that spaces breaks conservatively (for example, first break no earlier than 3 minutes and subsequent breaks at least 6 minutes apart). The IMA SDK uses those cue points; HelloDev pauses the content while the ad plays and resumes it afterwards. Without a configured tag, no long-video mid-rolls are requested.

Ad inventory, targeting, fill, frequency and revenue depend on the ad provider and the account's approved placements. Do not ship Google's sample/test tags as a production revenue setup.
