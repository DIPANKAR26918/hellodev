import 'dart:typed_data';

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

    if (row == null) return null;
    final badge = await _client
        .from('verified_developer_badges')
        .select('user_id')
        .eq('user_id', userId)
        .maybeSingle();
    return DeveloperProfile.fromMap({
      ...row,
      'is_verified': badge != null,
    });
  }

  Future<DeveloperProfile?> fetchProfile(String profileId) async {
    final row = await _client
        .from('profiles')
        .select(
          'id, username, display_name, bio, avatar_url, github_url, '
          'website_url, tech_stack, is_private, collaboration_roles, availability_status',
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

    final badge = await _client
        .from('verified_developer_badges')
        .select('user_id')
        .eq('user_id', profileId)
        .maybeSingle();

    return DeveloperProfile.fromMap({
      ...row,
      'follow_status': followStatus,
      'is_verified': badge != null,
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

  Future<DateTime?> fetchCurrentDateOfBirth() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;

    final row = await _client
        .from('profile_private_details')
        .select('date_of_birth')
        .eq('user_id', userId)
        .maybeSingle();
    final value = row?['date_of_birth'] as String?;
    return value == null ? null : DateTime.tryParse(value);
  }

  Future<void> saveOnboardingIdentity({
    required String username,
    required DateTime dateOfBirth,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AuthException('Sign in before completing your profile.');
    }

    // Reserve the public handle first. The private date is stored separately
    // and is never selected by public profile queries.
    await _client
        .from('profiles')
        .update({'username': username})
        .eq('id', userId)
        .select('id')
        .single();

    await _client.from('profile_private_details').upsert({
      'user_id': userId,
      'date_of_birth': dateOfBirth.toIso8601String().split('T').first,
    });
  }

  Future<void> markOnboardingCompleted() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AuthException('Sign in before completing onboarding.');
    }

    final privateDetails = await _client
        .from('profile_private_details')
        .select('user_id')
        .eq('user_id', userId)
        .maybeSingle();
    if (privateDetails == null) {
      throw StateError('Complete your private account details first.');
    }

    await _client
        .from('profiles')
        .update({'onboarding_completed': true})
        .eq('id', userId)
        .select('id')
        .single();
  }

  static const profileAvatarBucket = 'hellodev-avatars';
  static const maxAvatarBytes = 5 * 1024 * 1024;

  Future<String> uploadAvatar(
    Uint8List bytes, {
    required String extension,
    required String contentType,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AuthException('Sign in before changing your profile photo.');
    }
    if (bytes.isEmpty || bytes.length > maxAvatarBytes) {
      throw ArgumentError('Profile photos must be smaller than 5 MB.');
    }

    const allowedTypes = <String, String>{
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'webp': 'image/webp',
      'heic': 'image/heic',
    };
    final normalizedExtension = extension.toLowerCase();
    final expectedType = allowedTypes[normalizedExtension];
    if (expectedType == null || expectedType != contentType.toLowerCase()) {
      throw ArgumentError('Choose a supported image file.');
    }

    final current = await _client
        .from('profiles')
        .select('avatar_url')
        .eq('id', userId)
        .single();
    final previousUrl = current['avatar_url'] as String?;

    final objectPath =
        '$userId/profile/${DateTime.now().microsecondsSinceEpoch}.$normalizedExtension';
    await _client.storage.from(profileAvatarBucket).uploadBinary(
      objectPath,
      bytes,
      fileOptions: FileOptions(
        contentType: expectedType,
        cacheControl: '86400',
        upsert: false,
      ),
    );

    final publicUrl = _client.storage
        .from(profileAvatarBucket)
        .getPublicUrl(objectPath);
    try {
      await _client
          .from('profiles')
          .update({'avatar_url': publicUrl})
          .eq('id', userId)
          .select('id')
          .single();
    } catch (_) {
      try {
        await _client.storage.from(profileAvatarBucket).remove([objectPath]);
      } catch (_) {
        // Preserve the profile update error; the unused object can be cleaned later.
      }
      rethrow;
    }

    await _removePreviousAvatar(previousUrl, userId);
    return publicUrl;
  }

  Future<void> removeAvatar() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AuthException('Sign in before changing your profile photo.');
    }

    final current = await _client
        .from('profiles')
        .select('avatar_url')
        .eq('id', userId)
        .single();
    final previousUrl = current['avatar_url'] as String?;

    await _client
        .from('profiles')
        .update({'avatar_url': null})
        .eq('id', userId)
        .select('id')
        .single();

    await _removePreviousAvatar(previousUrl, userId);
  }

  Future<void> _removePreviousAvatar(String? url, String userId) async {
    final objectPath = _ownedAvatarPath(url, userId);
    if (objectPath == null) return;
    try {
      await _client.storage.from(profileAvatarBucket).remove([objectPath]);
    } catch (_) {
      // The profile already points to the new value; stale objects are harmless.
    }
  }

  String? _ownedAvatarPath(String? url, String userId) {
    if (url == null || url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final segments = uri.pathSegments;
    final bucketIndex = segments.indexOf(profileAvatarBucket);
    if (bucketIndex < 0 || bucketIndex + 1 >= segments.length) return null;

    final objectPath = segments.skip(bucketIndex + 1).join('/');
    if (!objectPath.startsWith('$userId/')) return null;
    return objectPath;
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
    required List<String> collaborationRoles,
    required String availabilityStatus,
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
          'collaboration_roles': collaborationRoles,
          'availability_status': availabilityStatus,
          'is_private': isPrivate,
        })
        .eq('id', userId)
        .select()
        .single();

    return DeveloperProfile.fromMap(row);
  }
}
