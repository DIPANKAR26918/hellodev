import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/providers/supabase_client_provider.dart';
import '../data/rust_engine_client.dart';
import '../data/social_repository.dart';
import '../domain/social_models.dart';

final socialRepositoryProvider = Provider<SocialRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return null;
  final engineUrl = AppConfig.rustEngineUrl.trim();
  final rustEngine = engineUrl.isEmpty
      ? null
      : RustEngineClient(client, engineUrl);
  if (rustEngine != null) ref.onDispose(rustEngine.dispose);
  return SocialRepository(client, rustEngine: rustEngine);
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
