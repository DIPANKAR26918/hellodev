import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/developer_post.dart';

class PostsRepository {
  PostsRepository(this._client);

  final SupabaseClient _client;

  static const _feedSelection =
      'id, author_id, post_type, title, body, repository_url, '
      'project_url, tech_stack, created_at, '
      'author:profiles!posts_author_id_fkey('
      'id, username, display_name, avatar_url)';

  Future<List<DeveloperPost>> fetchFeed() async {
    final rows = await _client
        .from('posts')
        .select(_feedSelection)
        .order('created_at', ascending: false)
        .limit(30);

    return rows
        .map((row) => DeveloperPost.fromMap(row))
        .toList(growable: false);
  }

  Future<void> createPost({
    required DeveloperPostType type,
    required String body,
    String? title,
    String? repositoryUrl,
    String? projectUrl,
    List<String> techStack = const [],
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AuthException('Sign in before publishing a post.');
    }

    await _client.from('posts').insert({
      'author_id': userId,
      'post_type': type.value,
      'title': _nullableTrimmed(title),
      'body': body.trim(),
      'repository_url': _nullableTrimmed(repositoryUrl),
      'project_url': _nullableTrimmed(projectUrl),
      'tech_stack': techStack,
    });
  }

  Future<bool> deletePost(String postId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AuthException('Sign in before deleting a post.');
    }

    final deleted = await _client
        .from('posts')
        .delete()
        .eq('id', postId)
        .eq('author_id', userId)
        .select('id');

    return deleted.isNotEmpty;
  }

  String? _nullableTrimmed(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}
