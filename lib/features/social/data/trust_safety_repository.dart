import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/trust_safety_models.dart';

class TrustSafetyRepository {
  TrustSafetyRepository(this._client);

  final SupabaseClient _client;

  String? get _userId => _client.auth.currentUser?.id;

  Future<List<SafetyAccount>> fetchBlockedAccounts() async {
    final rows = await _client
        .from('user_blocks')
        .select(
          'blocked_id, blocked:profiles!user_blocks_blocked_id_fkey('
          'id, username, display_name, avatar_url)',
        )
        .eq('blocker_id', _requireUserId())
        .order('created_at', ascending: false);

    return rows
        .map((row) {
          final value = row['blocked'];
          return value is Map
              ? SafetyAccount.fromMap(Map<String, dynamic>.from(value))
              : null;
        })
        .whereType<SafetyAccount>()
        .toList(growable: false);
  }

  Future<List<SafetyAccount>> fetchMutedAccounts() async {
    final rows = await _client
        .from('user_mutes')
        .select(
          'muted_user_id, muted:profiles!user_mutes_muted_user_id_fkey('
          'id, username, display_name, avatar_url)',
        )
        .eq('user_id', _requireUserId())
        .order('created_at', ascending: false);

    return rows
        .map((row) {
          final value = row['muted'];
          return value is Map
              ? SafetyAccount.fromMap(Map<String, dynamic>.from(value))
              : null;
        })
        .whereType<SafetyAccount>()
        .toList(growable: false);
  }

  Future<List<String>> fetchMutedKeywords() async {
    final rows = await _client
        .from('muted_keywords')
        .select('keyword')
        .eq('user_id', _requireUserId())
        .order('keyword');

    return rows
        .map((row) => row['keyword'] as String)
        .toList(growable: false);
  }

  Future<String> fetchCommentPermission() async {
    final row = await _client
        .from('profiles')
        .select('allow_comments_from')
        .eq('id', _requireUserId())
        .single();
    return row['allow_comments_from'] as String? ?? 'everyone';
  }

  Future<void> submitContentReport({
    required String targetType,
    required String targetId,
    required String reason,
    String details = '',
  }) async {
    if (!const {'post', 'profile', 'comment', 'story', 'message'}
        .contains(targetType)) {
      throw ArgumentError.value(targetType, 'targetType');
    }
    if (details.trim().length > 1000) {
      throw ArgumentError('Report details must be 1000 characters or fewer.');
    }
    await _client.from('content_reports').insert({
      'reporter_id': _requireUserId(),
      'target_type': targetType,
      'target_id': targetId,
      'reason': reason,
      'details': details.trim(),
    });
  }

  Future<List<UserContentReport>> fetchMyReports() async {
    final rows = await _client
        .from('content_reports')
        .select('id, target_type, reason, status, created_at')
        .eq('reporter_id', _requireUserId())
        .order('created_at', ascending: false)
        .limit(50);
    return rows
        .map((row) => UserContentReport.fromMap(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  Future<List<ActiveAccountRestriction>> fetchMyRestrictions() async {
    final rows = await _client.rpc<List<dynamic>>('get_my_trust_status');
    return rows
        .map(
          (row) => ActiveAccountRestriction.fromMap(
            Map<String, dynamic>.from(row as Map),
          ),
        )
        .toList(growable: false);
  }

  Future<List<String>> fetchMyAppealStatuses() async {
    final rows = await _client
        .from('moderation_appeals')
        .select('status')
        .eq('user_id', _requireUserId())
        .order('created_at', ascending: false)
        .limit(10);
    return rows
        .map((row) => row['status'] as String? ?? 'open')
        .toList(growable: false);
  }

  Future<bool> isModerator() async {
    return await _client.rpc<bool>('is_trust_moderator');
  }

  Future<List<ModerationQueueReport>> fetchModerationQueue() async {
    final rows = await _client.rpc<List<dynamic>>(
      'get_moderation_queue',
      params: {'p_limit': 50},
    );
    return rows
        .map(
          (row) => ModerationQueueReport.fromMap(
            Map<String, dynamic>.from(row as Map),
          ),
        )
        .toList(growable: false);
  }

  Future<List<ModerationAppeal>> fetchModerationAppeals() async {
    final rows = await _client.rpc<List<dynamic>>(
      'get_moderation_appeals_queue',
      params: {'p_limit': 50},
    );
    return rows
        .map(
          (row) => ModerationAppeal.fromMap(
            Map<String, dynamic>.from(row as Map),
          ),
        )
        .toList(growable: false);
  }

  Future<void> muteAccount(String accountId) async {
    if (accountId == _requireUserId()) return;
    await _client.from('user_mutes').insert({
      'user_id': _requireUserId(),
      'muted_user_id': accountId,
    });
  }

  Future<void> unmuteAccount(String accountId) async {
    await _client
        .from('user_mutes')
        .delete()
        .eq('user_id', _requireUserId())
        .eq('muted_user_id', accountId);
  }

  Future<void> unblockAccount(String accountId) async {
    await _client
        .from('user_blocks')
        .delete()
        .eq('blocker_id', _requireUserId())
        .eq('blocked_id', accountId);
  }

  Future<void> addMutedKeyword(String value) async {
    final keyword = value.trim().toLowerCase();
    if (keyword.length < 2 || keyword.length > 40 || keyword.contains(RegExp(r'\s'))) {
      throw ArgumentError('Muted words must be 2–40 characters with no spaces.');
    }
    await _client.from('muted_keywords').insert({
      'user_id': _requireUserId(),
      'keyword': keyword,
    });
  }

  Future<void> removeMutedKeyword(String keyword) async {
    await _client
        .from('muted_keywords')
        .delete()
        .eq('user_id', _requireUserId())
        .eq('keyword', keyword);
  }

  Future<void> updateCommentPermission(String value) async {
    if (!const {'everyone', 'followers', 'nobody'}.contains(value)) {
      throw ArgumentError.value(value, 'value');
    }
    await _client
        .from('profiles')
        .update({'allow_comments_from': value})
        .eq('id', _requireUserId());
  }

  Future<void> submitAppeal(String reason) async {
    await _client.rpc<String>(
      'submit_moderation_appeal',
      params: {'p_reason': reason.trim()},
    );
  }

  Future<void> reviewReport({
    required String reportId,
    required String action,
    String? note,
    int durationHours = 24,
  }) async {
    await _client.rpc<void>(
      'review_content_report',
      params: {
        'p_report_id': reportId,
        'p_action': action,
        'p_note': note,
        'p_duration_hours': durationHours,
      },
    );
  }

  Future<void> reviewAppeal({
    required String appealId,
    required String decision,
    String? note,
  }) async {
    await _client.rpc<void>(
      'review_moderation_appeal',
      params: {
        'p_appeal_id': appealId,
        'p_decision': decision,
        'p_note': note,
      },
    );
  }

  String _requireUserId() {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in to manage safety settings.');
    }
    return userId;
  }
}
