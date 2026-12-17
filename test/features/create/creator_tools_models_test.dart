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
        'media': [],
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

  group('Social media accessibility metadata', () {
    test('parses alt text and transcript from post media rows', () {
      final media = SocialMediaItem.fromMap(
        {
          'id': 'media-id',
          'storage_path': 'creator-id/posts/demo.mp4',
          'media_type': 'video',
          'alt_text': 'A screen recording of the project',
          'transcript': 'The build is now running.',
        },
        url: 'https://signed.example/demo',
      );

      expect(media.altText, 'A screen recording of the project');
      expect(media.transcript, 'The build is now running.');
    });
  });
}
