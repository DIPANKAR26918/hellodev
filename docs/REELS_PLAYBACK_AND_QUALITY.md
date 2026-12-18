# HelloDev Reels playback, cache and quality plan

## Progressive native cache

- Native video playback uses a loopback proxy and a bounded LRU cache: 64 MB RAM and 512 MB disk.
- MP4 is cached in 2 MB byte ranges. The next Reel is queued for its first two ranges (up to about 4 MB) before the swipe.
- The current video continues caching ranges as it plays. Controllers outside the active/next playback window are still released; cached ranges remain in the LRU cache for revisits until eviction.
- Cache keys include viewer ID and media ID, so different accounts on one device do not share private media cache entries.
- If the cache proxy cannot start or serve a URL, playback falls back to the original signed Supabase Storage URL. Web keeps using the browser's HTTP/video cache.

## Offline guarantee boundary

This is progressive bounded caching, not an unconditional full-download guarantee. If connectivity drops, playback can continue through byte ranges already present in RAM/disk cache. Once playback reaches a range that has not been downloaded yet, it must wait for connectivity or offer retry. Guaranteeing an entire long Reel offline requires downloading the full video before or during playback, which can consume substantial mobile data and storage.

## Adaptive quality requirement

The current post_media record points to one original MP4. One MP4 has one encoded resolution/bitrate, so Flutter cannot switch a viewer from 1080p to 480p merely by changing player settings.

A YouTube-style quality ladder requires a media-processing pipeline to generate an HLS master playlist with multiple renditions (for example 240p, 360p, 480p and 720p), store its manifest/segments, and provide a signed manifest URL. Native playback can then select an available variant based on bandwidth and buffer health. A separate mobile-data cap (for example max 480p on cellular) is needed; a '4G' label alone is not a reliable speed measurement.

This client-side cache change does not modify Supabase tables, policies, Storage objects, or existing video URLs.
