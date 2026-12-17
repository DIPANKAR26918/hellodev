# Creator Tools v2

Creator Tools v2 adds a native editing step to the Reel composer and persists subtitle tracks with published video media.

## Reel editing

- The composer can open a timeline editor for its single selected Reel video.
- The editor previews the source, lets the creator choose a start/end range, and exports the selected clip.
- Android, iOS and web trimming use the `video_trimmer` 6.x plugin; it does not bundle FFmpeg.
- The full-length selection can be applied without re-encoding the source.
- On web, trimming uses WebCodecs. Use a current Chrome, Edge or Safari browser, or Firefox 130 or later. The browser must support WebCodecs.
- Native output retains the supported MOV/M4V container where the plugin does so; other outputs are treated as MP4.

## Timed subtitles

- Creators can add, edit and remove subtitle cues with start/end times in seconds.
- Cues are stored as integer milliseconds relative to the published clip, not the untrimmed source.
- Applying a trim clips cues to the selected range and shifts them to the new clip start.
- Cues may not overlap; a Reel allows up to 250 cues and 300 characters per cue.
- Reels display the active cue during playback. Viewers can toggle CC from the Reel controls.
- Subtitle data is stored in `post_media.caption_tracks` and included in creator-draft media JSON so editing or publishing a saved draft does not discard it.

## Database validation

The migration `20261217164923_creator_tools_v2_caption_tracks.sql` adds a non-null JSONB caption-track column with an empty-array default. A database check function validates structure, integer time boundaries, ordering, non-empty text and cue limits. A second constraint prevents image media from carrying subtitle tracks. The secure creator-draft publishing function copies the validated tracks into the resulting post media rows.

## Boundaries

This phase does not publish to third-party networks. External cross-posting requires each platform's approved API, OAuth consent, token handling, and platform-specific permissions; no fake or local-only publish buttons are exposed. More advanced edit tools such as crop, speed, filters and audio mixing are separate future work.
