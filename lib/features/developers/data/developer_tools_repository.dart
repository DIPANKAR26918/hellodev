import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/developer_tools_models.dart';

class DeveloperToolsRepository {
  DeveloperToolsRepository(this._client);

  final SupabaseClient _client;

  String? get currentUserId => _client.auth.currentUser?.id;

  Future<List<DeveloperDirectoryEntry>> searchDevelopers(
    DeveloperSearchFilters filters,
  ) async {
    final userId = currentUserId;
    if (userId == null) return const [];

    final queryText = filters.query.trim().replaceAll(
      RegExp(r'[^a-zA-Z0-9 _.-]'),
      '',
    );
    if (filters.verifiedOnly) {
      final verifiedRows = await _client
          .from('verified_developer_badges')
          .select('user_id');
      final verifiedIds = verifiedRows
          .map((row) => row['user_id'] as String)
          .toList(growable: false);
      if (verifiedIds.isEmpty) return const [];
    }

    dynamic query = _client
        .from('profiles')
        .select(
          'id, username, display_name, bio, avatar_url, tech_stack, '
          'collaboration_roles, availability_status',
        )
        .eq('is_private', false)
        .neq('id', userId);

    if (queryText.isNotEmpty) {
      final pattern = '%$queryText%';
      query = query.or(
        'username.ilike.$pattern,display_name.ilike.$pattern,bio.ilike.$pattern',
      );
    }
    if (filters.skills.isNotEmpty) {
      query = query.overlaps('tech_stack', filters.skills);
    }
    if (filters.roles.isNotEmpty) {
      query = query.overlaps('collaboration_roles', filters.roles);
    }
    if (filters.availability != 'any') {
      query = query.eq('availability_status', filters.availability);
    }
    if (filters.verifiedOnly) {
      final rows = await _client
          .from('verified_developer_badges')
          .select('user_id');
      final verifiedIds = rows
          .map((row) => row['user_id'] as String)
          .toList(growable: false);
      if (verifiedIds.isEmpty) return const [];
      query = query.inFilter('id', verifiedIds);
    }

    final rows = await query.order('username').limit(50);
    final ids = rows.map((row) => row['id'] as String).toList(growable: false);
    final verifiedRows = ids.isEmpty
        ? const <Map<String, dynamic>>[]
        : await _client
              .from('verified_developer_badges')
              .select('user_id')
              .inFilter('user_id', ids);
    final verifiedIds = verifiedRows
        .map((row) => row['user_id'] as String)
        .toSet();

    final blockedRows = await _client
        .from('user_blocks')
        .select('blocker_id, blocked_id')
        .or('blocker_id.eq.$userId,blocked_id.eq.$userId');
    final blockedIds = <String>{};
    for (final row in blockedRows) {
      final blocker = row['blocker_id'] as String?;
      final blocked = row['blocked_id'] as String?;
      if (blocker == userId && blocked != null) blockedIds.add(blocked);
      if (blocked == userId && blocker != null) blockedIds.add(blocker);
    }

    return rows
        .where((row) => !blockedIds.contains(row['id']))
        .map((row) => DeveloperDirectoryEntry.fromMap({
              ...Map<String, dynamic>.from(row),
              'is_verified': verifiedIds.contains(row['id']),
            }))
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
