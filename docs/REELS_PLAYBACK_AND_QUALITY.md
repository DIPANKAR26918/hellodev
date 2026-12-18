# HelloDev Reels playback, RAM buffer and quality plan

## RAM-only progressive playback

- Reels use a loopback range proxy with a bounded **64 MB in-memory LRU cache**. Video bytes are not written to app storage or a persistent cache directory.
- MP4 is requested in **2 MB byte ranges**. A Reel of **12 MB or less** is loaded completely into RAM before playback begins. Larger Reels start with their first two ranges, then the native Android/iOS player continues requesting data ahead while it plays; those requested ranges are retained in RAM until the memory limit evicts older ranges.
- The next Reel's first two ranges (up to about 4 MB) are prefetched into RAM while the current Reel is playing.
- The cache is partitioned by signed-in viewer ID and media ID. Reissued Supabase signed URLs can reuse the same in-memory ranges for that viewer/media pair.
- The app's native video player also maintains its own playback buffer. If connectivity drops, playback can continue only while the remaining data is already in the native buffer or the RAM range cache. A long Reel is not guaranteed to finish offline if it reaches bytes that were never loaded.
- The RAM cache is process memory only. It is automatically lost when the app process exits; it is not an offline-download feature.

## Buffer progress UI

- A thin YouTube-style timeline uses the native player's buffered time ranges as the grey preloaded portion and the current playback position as the foreground progress.
- The timeline appears briefly when a Reel starts, then fades away during normal playback. It remains visible while the user manually pauses and can be tapped or dragged to seek.
- It does not remain permanently over the Reel.

## Adaptive quality requirement

The current `post_media` record points to one original MP4. One MP4 has one encoded resolution/bitrate, so Flutter cannot switch the viewer between 1080p/720p/480p simply by changing player settings.

A YouTube-style quality ladder requires a media-processing pipeline to generate an HLS master playlist with multiple renditions (for example 240p, 360p, 480p and 720p), store its manifest/segments, and provide a signed manifest URL. Native playback can then select an available variant based on bandwidth and buffer health. A separate mobile-data cap (for example max 480p on cellular) is needed; a '4G' label alone is not a reliable speed measurement.

This client-side change does not modify Supabase tables, policies, Storage objects, or existing video URLs.
