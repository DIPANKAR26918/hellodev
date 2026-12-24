import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/developer_tools_models.dart';

class DeveloperToolsRepository {
  DeveloperToolsRepository(this._client);

  final SupabaseClient _client;

  String? get currentUserId => _client.auth.currentUser?.id;

  Future<List<DeveloperDirectoryEntry>> searchDevelopers(
    DeveloperSearchFilters filters,
  ) async {
    if (currentUserId == null) return const [];

    final result = await _client.rpc<List<dynamic>>(
      'search_public_developers',
      params: {
        'p_query': filters.query.trim(),
        'p_skills': filters.skills,
        'p_roles': filters.roles,
        'p_availability': filters.availability,
        'p_verified_only': filters.verifiedOnly,
        'p_limit': 50,
      },
    );
    return result
        .map(
          (item) => DeveloperDirectoryEntry.fromMap(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList(growable: false);
  }

  Future<void> setNearbyDiscoveryLocation({
    required double latitude,
    required double longitude,
    required bool discoverable,
  }) async {
    if (currentUserId == null) {
      throw const AuthException('Sign in to update nearby discovery.');
    }
    await _client.rpc<bool>(
      'set_my_nearby_discovery_location',
      params: {
        'p_latitude': latitude,
        'p_longitude': longitude,
        'p_discoverable': discoverable,
      },
    );
  }

  Future<List<DeveloperDirectoryEntry>> searchNearbyDevelopers({
    int radiusKm = 50,
    int limit = 8,
  }) async {
    if (currentUserId == null) return const [];
    final rows = await _client.rpc<List<dynamic>>(
      'search_nearby_developers',
      params: {
        'p_radius_km': radiusKm,
        'p_limit': limit,
      },
    );
    return rows
        .map(
          (item) => DeveloperDirectoryEntry.fromMap(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList(growable: false);
  }

  Future<List<DeveloperDirectoryEntry>> findProjectMatches(
    String projectId,
  ) async {
    final result = await _client.rpc<List<dynamic>>(
      'get_developer_collaboration_matches',
      params: {'p_project_id': projectId, 'p_limit': 24},
    );
    return result
        .map((item) => DeveloperDirectoryEntry.fromMap(
              Map<String, dynamic>.from(item as Map),
            ))
        .toList(growable: false);
  }

  Future<List<DeveloperPortfolioItem>> fetchPortfolio(String userId) async {
    final rows = await _client
        .from('developer_portfolio_items')
        .select()
        .eq('user_id', userId)
        .order('is_featured', ascending: false)
        .order('display_order')
        .order('created_at', ascending: false)
        .limit(30);
    return rows
        .map(DeveloperPortfolioItem.fromMap)
        .toList(growable: false);
  }

  Future<String> addPortfolioItem({
    required String title,
    required String summary,
    required String category,
    required String? repositoryUrl,
    required String? demoUrl,
    required List<String> techStack,
    required bool isFeatured,
  }) async {
    final userId = currentUserId;
    if (userId == null) {
      throw const AuthException('Sign in to update your portfolio.');
    }
    final repository = _validatedUrl(repositoryUrl);
    final demo = _validatedUrl(demoUrl);
    if (repository == null && demo == null) {
      throw ArgumentError('Add a repository or live demo link.');
    }
    final row = await _client
        .from('developer_portfolio_items')
        .insert({
          'user_id': userId,
          'title': title.trim(),
          'summary': summary.trim(),
          'category': category,
          'repository_url': repository,
          'demo_url': demo,
          'tech_stack': techStack,
          'is_featured': isFeatured,
        })
        .select('id')
        .single();
    return row['id'] as String;
  }

  Future<void> removePortfolioItem(String itemId) async {
    await _client
        .from('developer_portfolio_items')
        .delete()
        .eq('id', itemId)
        .eq('user_id', currentUserId ?? '');
  }

  Future<DeveloperVerificationRequest?> fetchMyVerificationRequest() async {
    final userId = currentUserId;
    if (userId == null) return null;
    final row = await _client
        .from('developer_verification_requests')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return row == null ? null : DeveloperVerificationRequest.fromMap(row);
  }

  Future<void> submitVerificationRequest({
    required String evidenceUrl,
    required String notes,
  }) async {
    final userId = currentUserId;
    if (userId == null) {
      throw const AuthException('Sign in to request verification.');
    }
    final uri = Uri.tryParse(evidenceUrl.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw ArgumentError('Use a valid HTTPS link as verification evidence.');
    }
    await _client.from('developer_verification_requests').insert({
      'user_id': userId,
      'evidence_url': uri.toString(),
      'notes': notes.trim(),
    });
  }

  String? _validatedUrl(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty) {
      throw ArgumentError('Portfolio links must use HTTPS.');
    }
    return uri.toString();
  }
}
