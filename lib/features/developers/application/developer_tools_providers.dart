import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/supabase_client_provider.dart';
import '../data/developer_tools_repository.dart';
import '../domain/developer_tools_models.dart';

final developerToolsRepositoryProvider = Provider<DeveloperToolsRepository?>(
  (ref) {
    final client = ref.watch(supabaseClientProvider);
    return client == null ? null : DeveloperToolsRepository(client);
  },
);

final developerDirectorySearchProvider = FutureProvider.family<
    List<DeveloperDirectoryEntry>, DeveloperSearchFilters>((ref, filters) async {
  final repository = ref.watch(developerToolsRepositoryProvider);
  if (repository == null) return const [];
  return repository.searchDevelopers(filters);
});

final nearbyDeveloperSearchProvider =
    FutureProvider<List<DeveloperDirectoryEntry>>((ref) async {
  final repository = ref.watch(developerToolsRepositoryProvider);
  if (repository == null) return const [];
  return repository.searchNearbyDevelopers();
});

final developerProjectMatchesProvider = FutureProvider.family<
    List<DeveloperDirectoryEntry>, String>((ref, projectId) async {
  final repository = ref.watch(developerToolsRepositoryProvider);
  if (repository == null) return const [];
  return repository.findProjectMatches(projectId);
});

final developerPortfolioProvider = FutureProvider.family<
    List<DeveloperPortfolioItem>, String>((ref, userId) async {
  final repository = ref.watch(developerToolsRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchPortfolio(userId);
});

final myDeveloperVerificationRequestProvider =
    FutureProvider<DeveloperVerificationRequest?>((ref) async {
  final repository = ref.watch(developerToolsRepositoryProvider);
  return repository?.fetchMyVerificationRequest();
});
