import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/social/domain/feed_ranker.dart';
import 'package:hellodev/features/social/domain/social_models.dart';

SocialPost post({
  required String id,
  required String authorId,
  required DateTime createdAt,
  List<String> topicSlugs = const [],
  bool isFollowing = false,
  int likes = 0,
}) {
  return SocialPost(
    id: id,
    authorId: authorId,
    authorUsername: authorId,
    authorDisplayName: authorId,
    authorAvatarUrl: null,
    format: SocialPostFormat.post,
    postType: 'build_log',
    title: null,
    caption: 'Build update',
    media: const [],
    likesCount: likes,
    commentsCount: 0,
    repostsCount: 0,
    viewsCount: 0,
    isLiked: false,
    isSaved: false,
    isReposted: false,
    isFollowing: isFollowing,
    createdAt: createdAt,
    topicSlugs: topicSlugs,
  );
}

void main() {
  final now = DateTime.utc(2026, 12, 18, 12);

  test('fresh content wins over an older highly-liked post', () {
    final result = FeedRanker.rank(
      posts: [
        post(
          id: 'old',
          authorId: 'alice',
          createdAt: now.subtract(const Duration(days: 8)),
          likes: 5000,
        ),
        post(
          id: 'fresh',
          authorId: 'bob',
          createdAt: now.subtract(const Duration(minutes: 5)),
        ),
      ],
      followedTopicSlugs: const {},
      now: now,
    );

    expect(result.posts.first.id, 'fresh');
  });

  test('followed topics contribute a meaningful ranking signal', () {
    final result = FeedRanker.rank(
      posts: [
        post(
          id: 'general',
          authorId: 'alice',
          createdAt: now.subtract(const Duration(hours: 1)),
        ),
        post(
          id: 'flutter',
          authorId: 'bob',
          createdAt: now.subtract(const Duration(hours: 1)),
          topicSlugs: const ['flutter-dart'],
        ),
      ],
      followedTopicSlugs: const {'flutter-dart'},
      now: now,
    );

    expect(result.posts.first.id, 'flutter');
    expect(result.scores['flutter'], greaterThan(result.scores['general']!));
  });

  test('ranking diversifies creators when scores are otherwise similar', () {
    final result = FeedRanker.rank(
      posts: [
        post(id: 'alice-1', authorId: 'alice', createdAt: now),
        post(id: 'alice-2', authorId: 'alice', createdAt: now),
        post(id: 'bob-1', authorId: 'bob', createdAt: now),
      ],
      followedTopicSlugs: const {},
      now: now,
    );

    expect(result.posts.take(2).map((item) => item.authorId).toSet(), {
      'alice',
      'bob',
    });
  });

  test('results respect the requested limit and remove duplicate IDs', () {
    final duplicate = post(id: 'same', authorId: 'alice', createdAt: now);
    final result = FeedRanker.rank(
      posts: [
        duplicate,
        duplicate,
        post(id: 'second', authorId: 'bob', createdAt: now),
      ],
      followedTopicSlugs: const {},
      now: now,
      limit: 1,
    );

    expect(result.posts, hasLength(1));
    expect(result.scores.keys.toSet(), {'same', 'second'});
  });
}
