import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/create/domain/creator_tools_models.dart';
import 'package:hellodev/features/social/domain/social_models.dart';

void main() {
  group('Creator topic models', () {
    test('parses curated topics', () {
      final topic = CreatorTopic.fromMap({
        'id': 'topic-id',
        'slug': 'flutter-dart',
        'label': 'Flutter & Dart',
        'sort_order': 7,
      });

      expect(topic.slug, 'flutter-dart');
      expect(topic.label, 'Flutter & Dart');
      expect(topic.sortOrder, 7);
    });
  });

  group('Creator draft models', () {
    test('parses draft status, scheduling and private media metadata', () {
      final draft = CreatorDraft.fromMap({
        'id': 'draft-id',
        'author_id': 'creator-id',
        'post_type': 'project_showcase',
        'post_format': 'reel',
        'title': 'My build',
        'body': 'A short demo',
        'repository_url': 'https://github.com/example/repo',
        'project_url': 'https://example.dev',
        'tech_stack': ['Flutter', 'Supabase'],
        'topic_slugs': ['flutter-dart'],
        'visibility': 'followers',
        'media': [
          {
            'storage_path': 'creator-id/creator-drafts/video.mp4',
            'media_type': 'video',
            'thumbnail_path': 'creator-id/creator-drafts/cover.jpg',
            'alt_text': 'A preview of the app dashboard',
            'transcript': 'Here is the app running.',
            'sort_order': 0,
            'url': 'https://signed.example/video',
            'thumbnail_url': 'https://signed.example/cover',
          },
        ],
        'status': 'scheduled',
        'scheduled_at': '2026-12-20T10:30:00.000Z',
        'published_post_id': null,
        'attempt_count': 0,
        'last_error': null,
        'created_at': '2026-12-17T10:00:00.000Z',
        'updated_at': '2026-12-17T11:00:00.000Z',
      });

      expect(draft.isScheduled, isTrue);
      expect(draft.isPublished, isFalse);
      expect(draft.title, 'My build');
      expect(draft.topicSlugs, ['flutter-dart']);
      expect(draft.techStack, ['Flutter', 'Supabase']);
      expect(draft.media, hasLength(1));
      expect(draft.media.single.altText, 'A preview of the app dashboard');
      expect(draft.media.single.transcript, 'Here is the app running.');
      expect(draft.media.single.thumbnailUrl, 'https://signed.example/cover');
      expect(draft.scheduledAt, isNotNull);
    });

    test('handles a draft with no media and no schedule', () {
      final draft = CreatorDraft.fromMap({
        'id': 'draft-id',
        'author_id': 'creator-id',
        'media': <Map<String, dynamic>>[],
        'status': 'draft',
      });

      expect(draft.media, isEmpty);
      expect(draft.scheduledAt, isNull);
      expect(draft.lastError, isNull);
    });
  });

  group('Creator analytics models', () {
    test('parses real aggregate counters and daily activity', () {
      final analytics = CreatorAnalytics.fromMap({
        'published_posts': 4,
        'likes': 32,
        'comments': 8,
        'reposts': 3,
        'last_7_days': [
          {
            'day': '2026-12-17',
            'posts': 1,
            'likes': 7,
            'comments': 2,
            'reposts': 1,
          },
        ],
      });

      expect(analytics.publishedPosts, 4);
      expect(analytics.likes, 32);
      expect(analytics.comments, 8);
      expect(analytics.reposts, 3);
      expect(analytics.lastSevenDays, hasLength(1));
      expect(analytics.lastSevenDays.single.posts, 1);
    });
  });

  group('Timed Reel subtitle tracks', () {
    test('parses valid time-coded cues', () {
      final cues = SocialCaptionCue.parseList([
        {'start_ms': 0, 'end_ms': 1200, 'text': 'Hello builders'},
        {'start_ms': 1400, 'end_ms': 2300, 'text': 'Welcome to HelloDev'},
      ]);

      expect(cues, hasLength(2));
      expect(cues.first.startMs, 0);
      expect(cues.first.endMs, 1200);
      expect(cues.last.text, 'Welcome to HelloDev');
      expect(cues.last.toJson(), {
        'start_ms': 1400,
        'end_ms': 2300,
        'text': 'Welcome to HelloDev',
      });
    });

    test('rejects overlapping, unordered and empty subtitle cues', () {
      expect(
        SocialCaptionCue.parseList([
          {'start_ms': 0, 'end_ms': 1200, 'text': 'First'},
          {'start_ms': 1100, 'end_ms': 1800, 'text': 'Overlapping'},
        ]),
        isEmpty,
      );
      expect(
        SocialCaptionCue.parseList([
          {'start_ms': 1500, 'end_ms': 2000, 'text': 'Later'},
          {'start_ms': 500, 'end_ms': 1000, 'text': 'Earlier'},
        ]),
        isEmpty,
      );
      expect(
        SocialCaptionCue.parseList([
          {'start_ms': 0, 'end_ms': 1000, 'text': '   '},
        ]),
        isEmpty,
      );
    });

    test('clips and shifts cues to the trimmed video timeline', () {
      final trimmed = SocialCaptionCue.trimToRange(
        const [
          SocialCaptionCue(startMs: 0, endMs: 2000, text: 'Opening'),
          SocialCaptionCue(startMs: 2500, endMs: 4000, text: 'Closing'),
          SocialCaptionCue(startMs: 4500, endMs: 5000, text: 'Outside clip'),
        ],
        startMs: 1500,
        endMs: 3000,
      );

      expect(trimmed, hasLength(2));
      expect(
        trimmed.map((cue) => [cue.startMs, cue.endMs, cue.text]).toList(),
        [
          [0, 500, 'Opening'],
          [1000, 1500, 'Closing'],
        ],
      );
    });

    test('restores subtitle cues from saved creator draft media', () {
      final media = CreatorDraftMedia.fromMap({
        'storage_path': 'creator-id/creator-drafts/reel.mp4',
        'media_type': 'video',
        'caption_tracks': [
          {'start_ms': 400, 'end_ms': 1400, 'text': 'A saved subtitle'},
        ],
      });

      expect(media.captionTracks, hasLength(1));
      expect(media.captionTracks.single.startMs, 400);
      expect(media.captionTracks.single.text, 'A saved subtitle');
    });
  });

  group('Social media accessibility metadata', () {
    test('parses alt text and transcript from post media rows', () {
      final media = SocialMediaItem.fromMap({
        'id': 'media-id',
        'storage_path': 'creator-id/posts/demo.mp4',
        'media_type': 'video',
        'alt_text': 'A screen recording of the project',
        'transcript': 'The build is now running.',
      }, url: 'https://signed.example/demo');

      expect(media.altText, 'A screen recording of the project');
      expect(media.transcript, 'The build is now running.');
    });
  });
}
