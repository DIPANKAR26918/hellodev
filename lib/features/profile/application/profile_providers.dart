import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/supabase_client_provider.dart';
import '../data/profile_repository.dart';
import '../domain/developer_profile.dart';

final profileRepositoryProvider = Provider<ProfileRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : ProfileRepository(client);
});

final currentDeveloperProfileProvider = FutureProvider<DeveloperProfile?>((
  ref,
) async {
  final repository = ref.watch(profileRepositoryProvider);
  return repository?.fetchCurrentProfile();
});

final currentDeveloperProfileStatsProvider =
    FutureProvider<DeveloperProfileStats>((ref) async {
      final repository = ref.watch(profileRepositoryProvider);
      if (repository == null) {
        return const DeveloperProfileStats(
          posts: 0,
          followers: 0,
          following: 0,
        );
      }
      return repository.fetchProfileStats();
    });

final publicDeveloperProfileProvider =
    FutureProvider.family<DeveloperProfile?, String>((ref, profileId) async {
      final repository = ref.watch(profileRepositoryProvider);
      return repository?.fetchProfile(profileId);
    });

final publicDeveloperProfileStatsProvider =
    FutureProvider.family<DeveloperProfileStats, String>((
      ref,
      profileId,
    ) async {
      final repository = ref.watch(profileRepositoryProvider);
      if (repository == null) {
        return const DeveloperProfileStats(
          posts: 0,
          followers: 0,
          following: 0,
        );
      }
      return repository.fetchVisibleProfileStats(profileId);
    });
