import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/supabase_client_provider.dart';
import '../data/social_repository.dart';
import '../domain/social_models.dart';

final socialRepositoryProvider = Provider<SocialRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : SocialRepository(client);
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
  return repository.fetchPosts(followingOnly: followingOnly);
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
