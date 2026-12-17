import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/supabase_client_provider.dart';
import '../data/posts_repository.dart';
import '../domain/developer_post.dart';

final postsRepositoryProvider = Provider<PostsRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : PostsRepository(client);
});

final postsFeedProvider = FutureProvider<List<DeveloperPost>>((ref) async {
  final repository = ref.watch(postsRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchFeed();
});
