import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../social/application/social_providers.dart';
import '../domain/creator_tools_models.dart';

final creatorTopicsProvider = FutureProvider<List<CreatorTopic>>((ref) async {
  final repository = ref.watch(socialRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchCreatorTopics();
});

final creatorDraftsProvider = FutureProvider<List<CreatorDraft>>((ref) async {
  final repository = ref.watch(socialRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchCreatorDrafts();
});

final creatorDraftProvider = FutureProvider.family<CreatorDraft, String>((
  ref,
  draftId,
) async {
  final repository = ref.watch(socialRepositoryProvider);
  if (repository == null) {
    throw StateError('Sign in to open Creator Studio drafts.');
  }
  return repository.fetchCreatorDraft(draftId);
});

final creatorAnalyticsProvider = FutureProvider<CreatorAnalytics>((ref) async {
  final repository = ref.watch(socialRepositoryProvider);
  if (repository == null) {
    return const CreatorAnalytics(
      publishedPosts: 0,
      likes: 0,
      comments: 0,
      reposts: 0,
      lastSevenDays: [],
    );
  }
  return repository.fetchCreatorAnalytics();
});
