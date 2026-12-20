import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/supabase_client_provider.dart';
import '../data/github_api_client.dart';
import '../domain/github_models.dart';

final currentGitHubAccountProvider =
    FutureProvider<GitHubAccount?>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null || client.auth.currentUser == null) return null;

  final identities = await client.auth.getUserIdentities();
  for (final identity in identities) {
    if (identity.provider == 'github') {
      return GitHubAccount.fromIdentity(identity);
    }
  }
  return null;
});

final gitHubApiClientProvider = Provider<GitHubApiClient>((ref) {
  final client = GitHubApiClient();
  ref.onDispose(client.close);
  return client;
});

final gitHubRepositoriesProvider =
    FutureProvider.family<List<GitHubRepository>, String>((ref, username) {
  final api = ref.watch(gitHubApiClientProvider);
  return api.fetchPublicRepositories(username);
});
