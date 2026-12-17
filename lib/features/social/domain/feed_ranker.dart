import 'dart:math' as math;

import 'social_models.dart';

class FeedRankResult {
  const FeedRankResult({
    required this.posts,
    required this.scores,
  });

  final List<SocialPost> posts;
  final Map<String, double> scores;
}

/// A transparent ranking heuristic for the first recommendation iteration.
///
/// Scores reward fresh work, followed topics, creators the user follows, and
/// genuine engagement. A per-author penalty then prevents one creator from
/// occupying the whole feed. This is deliberately deterministic and is not
/// presented as machine learning.
class FeedRanker {
  const FeedRanker._();

  static FeedRankResult rank({
    required List<SocialPost> posts,
    required Set<String> followedTopicSlugs,
    required DateTime now,
    int limit = 30,
  }) {
    if (limit <= 0 || posts.isEmpty) {
      return const FeedRankResult(
        posts: <SocialPost>[],
        scores: <String, double>{},
      );
    }

    final unique = <String, SocialPost>{};
    for (final post in posts) {
      unique.putIfAbsent(post.id, () => post);
    }

    final scores = <String, double>{};
    for (final post in unique.values) {
      final ageHours = math
          .max(0.0, now.difference(post.createdAt).inMinutes / 60.0)
          .toDouble();
      final freshness = math
          .max(0.0, 42.0 - (ageHours * 0.35))
          .toDouble();
      final topicMatches = post.topicSlugs
          .where(followedTopicSlugs.contains)
          .length;
      final topicAffinity = math
          .min(30.0, topicMatches * 15.0)
          .toDouble();
      final followedCreator = post.isFollowing ? 10.0 : 0.0;
      final engagement = post.likesCount +
          (post.commentsCount * 2) +
          (post.repostsCount * 2);
      final engagementSignal = math
          .min(18.0, math.log(1.0 + engagement) * 4.5)
          .toDouble();
      scores[post.id] = (
        freshness + topicAffinity + followedCreator + engagementSignal
      ).toDouble();
    }

    final remaining = unique.values.toList();
    final selected = <SocialPost>[];
    final authorCounts = <String, int>{};

    while (remaining.isNotEmpty && selected.length < limit) {
      remaining.sort((a, b) {
        final aScore = scores[a.id]! -
            ((authorCounts[a.authorId] ?? 0) * 14.0);
        final bScore = scores[b.id]! -
            ((authorCounts[b.authorId] ?? 0) * 14.0);
        final byScore = bScore.compareTo(aScore);
        if (byScore != 0) return byScore;
        return b.createdAt.compareTo(a.createdAt);
      });

      final next = remaining.removeAt(0);
      selected.add(next);
      authorCounts.update(
        next.authorId,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }

    return FeedRankResult(
      posts: List<SocialPost>.unmodifiable(selected),
      scores: Map<String, double>.unmodifiable(scores),
    );
  }
}
