import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/developer_profile.dart';

class ProfileRepository {
  ProfileRepository(this._client);

  final SupabaseClient _client;

  Future<DeveloperProfile?> fetchCurrentProfile() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;

    final row = await _client
        .from('profiles')
        .select()
        .eq('id', userId)
        .maybeSingle();

    return row == null ? null : DeveloperProfile.fromMap(row);
  }

  Future<DeveloperProfile?> fetchProfile(String profileId) async {
    final row = await _client
        .from('profiles')
        .select(
          'id, username, display_name, bio, avatar_url, github_url, '
          'website_url, tech_stack, is_private',
        )
        .eq('id', profileId)
        .maybeSingle();

    if (row == null) return null;

    var followStatus = 'none';
    final viewerId = _client.auth.currentUser?.id;
    if (viewerId != null && viewerId != profileId) {
      final relationship = await _client
          .from('follows')
          .select('status')
          .eq('follower_id', viewerId)
          .eq('following_id', profileId)
          .maybeSingle();
      followStatus = relationship?['status'] as String? ?? 'none';
    }

    return DeveloperProfile.fromMap({
      ...row,
      'follow_status': followStatus,
    });
  }

  Future<DeveloperProfileStats> fetchVisibleProfileStats(
    String profileId,
  ) async {
    final result = await _client.rpc<Map<String, dynamic>>(
      'get_visible_profile_stats',
      params: {'p_profile_id': profileId},
    );

    int count(String key) => (result[key] as num?)?.toInt() ?? 0;

    return DeveloperProfileStats(
      posts: count('posts'),
      followers: count('followers'),
      following: count('following'),
    );
  }

  Future<DeveloperProfileStats> fetchProfileStats() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return const DeveloperProfileStats(posts: 0, followers: 0, following: 0);
    }

    final values = await Future.wait<int>([
      _countPosts(userId),
      _countFollows(userId, ownerColumn: 'following_id'),
      _countFollows(userId, ownerColumn: 'follower_id'),
    ]);

    return DeveloperProfileStats(
      posts: values[0],
      followers: values[1],
      following: values[2],
    );
  }

  Future<int> _countFollows(
    String userId, {
    required String ownerColumn,
  }) async {
    const pageSize = 1000;
    var offset = 0;
    var total = 0;

    while (true) {
      final rows = await _client
          .from('follows')
          .select(ownerColumn)
          .eq(ownerColumn, userId)
          .eq('status', 'accepted')
          .order('created_at')
          .range(offset, offset + pageSize - 1);
      total += rows.length;
      if (rows.length < pageSize) return total;
      offset += pageSize;
    }
  }

  Future<int> _countPosts(String userId) async {
    const pageSize = 1000;
    var offset = 0;
    var total = 0;

    while (true) {
      final rows = await _client
          .from('posts')
          .select('id')
          .eq('author_id', userId)
          .order('created_at')
          .range(offset, offset + pageSize - 1);
      total += rows.length;
      if (rows.length < pageSize) return total;
      offset += pageSize;
    }
  }

  Future<bool> isUsernameAvailable(String username) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return false;

    final row = await _client
        .from('profiles')
        .select('id')
        .eq('username', username)
        .neq('id', userId)
        .maybeSingle();

    return row == null;
  }

  Future<DeveloperProfile> updateCurrentProfile({
    required String username,
    required String displayName,
    required String bio,
    required String? githubUrl,
    required String? websiteUrl,
    required List<String> techStack,
    required bool isPrivate,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AuthException('You must be signed in to edit your profile.');
    }

    final row = await _client
        .from('profiles')
        .update({
          'username': username,
          'display_name': displayName,
          'bio': bio,
          'github_url': githubUrl,
          'website_url': websiteUrl,
          'tech_stack': techStack,
          'is_private': isPrivate,
        })
        .eq('id', userId)
        .select()
        .single();

    return DeveloperProfile.fromMap(row);
  }
}
