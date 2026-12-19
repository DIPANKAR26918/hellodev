import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/supabase_client_provider.dart';
import '../../profile/data/profile_repository.dart';
import '../../profile/domain/developer_profile.dart';
import '../data/social_repository.dart';
import '../domain/social_models.dart';

final socialRepositoryProvider = Provider<SocialRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : SocialRepository(client);
});


class HomeLandingData {
  const HomeLandingData({
    required this.profile,
    required this.stories,
    required this.feedMode,
    required this.posts,
  });

  final DeveloperProfile? profile;
  final List<SocialStory> stories;
  final String feedMode;
  final List<SocialPost> posts;
}

/// Loads the first Home view as one unit. Profile, Stories, feed preferences
/// and the recommended feed are started together so the UI never swaps from
/// placeholder identity to profile data and then to feed content.
final homeLandingProvider = FutureProvider<HomeLandingData>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return const HomeLandingData(
      profile: null,
      stories: [],
      feedMode: 'recommended',
      posts: [],
    );
  }

  final social = SocialRepository(client);
  final profiles = ProfileRepository(client);

  final profileFuture = profiles.fetchCurrentProfile();
  final storiesFuture = social.fetchStories();
  final preferencesFuture = social.fetchFeedPreferences();
  final postsFuture = preferencesFuture.then((preferences) {
    return switch (preferences.defaultFeedMode) {
      'latest' => social.fetchLatestPosts(),
      'following' => social.fetchFollowingPosts(),
      _ => social.fetchRecommendedPosts(feedPreferences: preferences),
    };
  });

  final bootstrapValues = await Future.wait<Object?>([
    profileFuture,
    storiesFuture,
    preferencesFuture,
    postsFuture,
  ]);
  final profile = bootstrapValues[0] as DeveloperProfile?;
  final stories = bootstrapValues[1] as List<SocialStory>;
  final preferences = bootstrapValues[2] as FeedPreferences;
  final posts = bootstrapValues[3] as List<SocialPost>;

  final feedMode = switch (preferences.defaultFeedMode) {
    'latest' => 'latest',
    'following' => 'following',
    _ => 'recommended',
  };

  return HomeLandingData(
    profile: profile,
    stories: stories,
    feedMode: feedMode,
    posts: posts,
  );
});

final storiesProvider = FutureProvider<List<SocialStory>>((ref) async {
  final repository = ref.watch(socialRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchStories();
});

final homeFeedProvider = FutureProvider.family<List<SocialPost>, bool>((
  ref,
  followingOnly,
) async {
  final repository = ref.watch(socialRepositoryProvider);
  if (repository == null) return const [];
  return followingOnly
      ? repository.fetchFollowingPosts()
      : repository.fetchPosts();
});

final profilePostsProvider = FutureProvider.family<List<SocialPost>, String>((
  ref,
  authorId,
) async {
  final repository = ref.watch(socialRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchPosts(authorId: authorId, limit: 90);
});

final feedPreferencesProvider = FutureProvider<FeedPreferences>((ref) async {
  final repository = ref.watch(socialRepositoryProvider);
  if (repository == null) {
    return const FeedPreferences(
      defaultFeedMode: 'recommended',
      experimentVariant: 'balanced_v1',
    );
  }
  return repository.fetchFeedPreferences();
});

final recommendedFeedProvider = FutureProvider<List<SocialPost>>((ref) async {
  final repository = ref.watch(socialRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchRecommendedPosts();
});

final latestFeedProvider = FutureProvider<List<SocialPost>>((ref) async {
  final repository = ref.watch(socialRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchLatestPosts();
});

final popularReelsProvider = FutureProvider<List<SocialPost>>((ref) async {
  final repository = ref.watch(socialRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchReels(popular: true);
});

final reelsFeedProvider = FutureProvider<List<SocialPost>>((ref) async {
  final repository = ref.watch(socialRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchReels();
});

final suggestedCreatorsProvider = FutureProvider<List<SocialCreator>>((
  ref,
) async {
  final repository = ref.watch(socialRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchSuggestedCreators();
});

final creatorSearchProvider =
    FutureProvider.family<List<SocialCreator>, String>((ref, query) async {
      final repository = ref.watch(socialRepositoryProvider);
      if (repository == null || query.trim().isEmpty) return const [];
      return repository.searchCreators(query.trim());
    });

final postCommentsProvider = FutureProvider.family<List<SocialComment>, String>(
  (ref, postId) async {
    final repository = ref.watch(socialRepositoryProvider);
    if (repository == null) return const [];
    return repository.fetchComments(postId);
  },
);
