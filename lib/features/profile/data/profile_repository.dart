import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/developer_profile.dart';

class ProfileRepository {
  ProfileRepository(this._client);

  final SupabaseClient _client;

  Future<DeveloperProfile?> getByUserId(String userId) async {
    final row = await _client
        .from('profiles')
        .select()
        .eq('id', userId)
        .maybeSingle();

    if (row == null) {
      return null;
    }

    return DeveloperProfile.fromMap(row);
  }

  Future<bool> isUsernameAvailable({
    required String username,
    required String currentUserId,
  }) async {
    final existing = await _client
        .from('profiles')
        .select('id')
        .eq('username', username)
        .neq('id', currentUserId)
        .maybeSingle();

    return existing == null;
  }

  Future<DeveloperProfile> saveProfile({
    required String userId,
    required String username,
    required String displayName,
    required String bio,
    required List<String> techStack,
    String? avatarUrl,
    String? githubUrl,
    String? websiteUrl,
  }) async {
    final row = await _client
        .from('profiles')
        .upsert(
          {
            'id': userId,
            'username': username,
            'display_name': displayName,
            'bio': bio,
            'avatar_url': avatarUrl,
            'github_url': githubUrl,
            'website_url': websiteUrl,
            'tech_stack': techStack,
            'onboarding_completed': true,
          },
          onConflict: 'id',
        )
        .select()
        .single();

    return DeveloperProfile.fromMap(row);
  }
}
