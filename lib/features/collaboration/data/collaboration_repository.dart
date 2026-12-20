import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/developer_session.dart';

class CollaborationRepository {
  CollaborationRepository(this._client);

  final SupabaseClient _client;

  String? get currentUserId => _client.auth.currentUser?.id;

  Future<List<DeveloperSession>> fetchLiveSessions() async {
    final rows = await _client
        .from('developer_sessions')
        .select(
          '*, host:profiles!developer_sessions_host_id_fkey(username,display_name,avatar_url), '
          'participants:developer_session_participants(user_id,role,profile:profiles!developer_session_participants_user_id_fkey(username,display_name,avatar_url))',
        )
        .eq('visibility', 'public')
        .eq('status', 'live')
        .order('created_at', ascending: false)
        .limit(40);
    return rows.map(DeveloperSession.fromMap).toList(growable: false);
  }

  Future<DeveloperSession> fetchSession(String sessionId) async {
    final row = await _client
        .from('developer_sessions')
        .select(
          '*, host:profiles!developer_sessions_host_id_fkey(username,display_name,avatar_url), '
          'participants:developer_session_participants(user_id,role,profile:profiles!developer_session_participants_user_id_fkey(username,display_name,avatar_url))',
        )
        .eq('id', sessionId)
        .single();
    return DeveloperSession.fromMap(row);
  }

  Stream<List<Map<String, dynamic>>> watchSession(String sessionId) {
    return _client
        .from('developer_sessions')
        .stream(primaryKey: ['id'])
        .eq('id', sessionId);
  }

  Stream<List<Map<String, dynamic>>> watchParticipants(String sessionId) {
    return _client
        .from('developer_session_participants')
        .stream(primaryKey: ['session_id', 'user_id'])
        .eq('session_id', sessionId);
  }

  Stream<List<Map<String, dynamic>>> watchMessages(String sessionId) {
    return _client
        .from('developer_session_messages')
        .stream(primaryKey: ['id'])
        .eq('session_id', sessionId)
        .order('created_at');
  }

  Future<String> createSession({
    required String title,
    required String description,
    required String sessionKind,
    required String programmingLanguage,
    required String topic,
    String? projectId,
  }) async {
    final userId = currentUserId;
    if (userId == null) {
      throw const AuthException('Sign in to start a coding session.');
    }
    final row = await _client
        .from('developer_sessions')
        .insert({
          'host_id': userId,
          'project_id': projectId,
          'title': title.trim(),
          'description': description.trim(),
          'session_kind': sessionKind,
          'programming_language': programmingLanguage.trim(),
          'topic': topic.trim(),
          'visibility': 'public',
          'status': 'live',
        })
        .select('id')
        .single();
    return row['id'] as String;
  }

  Future<void> joinSession(String sessionId) async {
    final userId = currentUserId;
    if (userId == null) {
      throw const AuthException('Sign in to join a coding session.');
    }
    await _client.from('developer_session_participants').upsert(
      {
        'session_id': sessionId,
        'user_id': userId,
        'role': 'participant',
      },
      onConflict: 'session_id,user_id',
      ignoreDuplicates: true,
    );
  }

  Future<void> leaveSession(String sessionId) async {
    final userId = currentUserId;
    if (userId == null) return;
    await _client
        .from('developer_session_participants')
        .delete()
        .eq('session_id', sessionId)
        .eq('user_id', userId)
        .eq('role', 'participant');
  }

  Future<int> updateSharedCode({
    required String sessionId,
    required String code,
    required int expectedVersion,
  }) async {
    final version = await _client.rpc<int>(
      'update_developer_session_code',
      params: {
        'p_session_id': sessionId,
        'p_code': code,
        'p_expected_version': expectedVersion,
      },
    );
    return version;
  }

  Future<void> sendMessage({
    required String sessionId,
    required String body,
  }) async {
    final userId = currentUserId;
    final trimmed = body.trim();
    if (userId == null) {
      throw const AuthException('Sign in to send a message.');
    }
    if (trimmed.isEmpty || trimmed.length > 2000) {
      throw ArgumentError('Messages must contain 1–2000 characters.');
    }
    await _client.from('developer_session_messages').insert({
      'session_id': sessionId,
      'sender_id': userId,
      'body': trimmed,
    });
  }


  Future<void> updateVsCodeLiveShareUrl({
    required String sessionId,
    required String? url,
  }) async {
    final trimmed = url?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      final parsed = Uri.tryParse(trimmed);
      if (parsed == null ||
          parsed.scheme != 'https' ||
          !(parsed.host == 'prod.liveshare.vsengsaas.visualstudio.com' ||
            parsed.host == 'insiders.liveshare.vsengsaas.visualstudio.com' ||
            parsed.host.endsWith('.visualstudio.com'))) {
        throw ArgumentError('Paste a valid HTTPS Visual Studio Live Share link.');
      }
    }
    final userId = currentUserId;
    if (userId == null) {
      throw StateError('Sign in as the session host to manage VS Code sharing.');
    }
    final updated = await _client
        .from('developer_sessions')
        .update({'vscode_live_share_url': trimmed.isEmpty ? null : trimmed})
        .eq('id', sessionId)
        .eq('host_id', userId)
        .select('id')
        .maybeSingle();
    if (updated == null) {
      throw StateError('Only the session host can manage the VS Code link.');
    }
  }

  Future<void> endSession(String sessionId) async {
    await _client
        .from('developer_sessions')
        .update({
          'status': 'ended',
          'ended_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', sessionId);
  }
}
