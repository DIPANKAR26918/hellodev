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
