import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/supabase_client_provider.dart';
import '../data/developer_platform_repository.dart';
import '../domain/developer_platform.dart';

final developerPlatformRepositoryProvider =
    Provider<DeveloperPlatformRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : DeveloperPlatformRepository(client);
});

final developerRankSnapshotProvider =
    FutureProvider<DeveloperRankSnapshot>((ref) async {
  final repository = ref.watch(developerPlatformRepositoryProvider);
  return repository?.fetchMyRank() ?? const DeveloperRankSnapshot.empty();
});

final developerPlatformAccountsProvider =
    FutureProvider<List<DeveloperPlatformAccount>>((ref) async {
  final repository = ref.watch(developerPlatformRepositoryProvider);
  return repository?.fetchMyAccounts() ?? const [];
});


final developerContributionEventsProvider =
    FutureProvider<List<DeveloperContributionEvent>>((ref) async {
  final repository = ref.watch(developerPlatformRepositoryProvider);
  return repository?.fetchMyContributionEvents() ?? const [];
});
