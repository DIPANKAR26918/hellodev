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
          'participants:developer_session_participants(user_id,role,last_seen_at,profile:profiles!developer_session_participants_user_id_fkey(username,display_name,avatar_url))',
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
          'participants:developer_session_participants(user_id,role,last_seen_at,profile:profiles!developer_session_participants_user_id_fkey(username,display_name,avatar_url))',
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

  Stream<List<DeveloperSessionParticipant>> watchSessionParticipants(
    String sessionId,
  ) {
    return _client
        .from('developer_session_participants')
        .stream(primaryKey: ['session_id', 'user_id'])
        .eq('session_id', sessionId)
        .asyncMap((_) async {
          final rows = await _client
              .from('developer_session_participants')
              .select(
                'user_id,role,last_seen_at,profile:profiles!developer_session_participants_user_id_fkey(username,display_name,avatar_url)',
              )
              .eq('session_id', sessionId);
          return rows
              .map(
                (row) => DeveloperSessionParticipant.fromMap(
                  Map<String, dynamic>.from(row),
                ),
              )
              .where((participant) => participant.isCurrentlyActive)
              .toList(growable: false);
        });
  }

  Stream<List<Map<String, dynamic>>> watchMessages(String sessionId) {
    return _client
        .from('developer_session_messages')
        .stream(primaryKey: ['id'])
        .eq('session_id', sessionId)
        .order('created_at', ascending: false)
        .limit(200);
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
    await touchSessionPresence(sessionId);
  }

  Future<void> touchSessionPresence(String sessionId) async {
    await _client.rpc<void>(
      'touch_developer_session_presence',
      params: {'p_session_id': sessionId},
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


  Future<Set<String>> fetchMySessionMessageLikes(String sessionId) async {
    final messageIds = await _client.rpc<List<dynamic>>(
      'get_my_developer_session_message_likes',
      params: {'p_session_id': sessionId},
    );
    return messageIds.map((id) => id.toString()).toSet();
  }

  Future<bool> toggleSessionMessageLike(String messageId) async {
    final result = await _client.rpc<Map<String, dynamic>>(
      'toggle_developer_session_message_like',
      params: {'p_message_id': messageId},
    );
    return result['liked'] == true;
  }

  Future<void> setSessionMessagePinned(
    String messageId,
    bool pinned,
  ) async {
    await _client.rpc<dynamic>(
      'set_developer_session_message_pinned',
      params: {
        'p_message_id': messageId,
        'p_is_pinned': pinned,
      },
    );
  }

  Future<void> deleteSessionMessage(String messageId) async {
    await _client
        .from('developer_session_messages')
        .delete()
        .eq('id', messageId);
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


  Future<LiveRoomCredentials> createLiveRoomCredentials({
    required String sessionId,
  }) async {
    final response = await _client.functions.invoke(
      'livekit-room-token',
      body: {'sessionId': sessionId},
    );
    if (response.status < 200 || response.status >= 300) {
      final data = response.data;
      final message = data is Map ? data['error']?.toString() : null;
      throw StateError(
        message ?? 'Live Studio could not connect. Check the LiveKit server setup.',
      );
    }
    if (response.data is! Map) {
      throw const FormatException('The live room returned an invalid response.');
    }
    return LiveRoomCredentials.fromMap(
      Map<String, dynamic>.from(response.data as Map),
    );
  }

  Future<LiveBroadcastCredentials> startLiveBroadcast({
    required String sessionId,
  }) async {
    final response = await _client.functions.invoke(
      'start-live-broadcast',
      body: {'sessionId': sessionId},
    );
    if (response.status < 200 || response.status >= 300) {
      final data = response.data;
      final message = data is Map ? data['error']?.toString() : null;
      throw StateError(message ?? 'Could not start the live broadcast.');
    }
    if (response.data is! Map) {
      throw const FormatException('The broadcast service returned an invalid response.');
    }
    return LiveBroadcastCredentials.fromMap(
      Map<String, dynamic>.from(response.data as Map),
    );
  }

  Future<void> stopLiveBroadcast({required String sessionId}) async {
    final response = await _client.functions.invoke(
      'stop-live-broadcast',
      body: {'sessionId': sessionId},
    );
    if (response.status < 200 || response.status >= 300) {
      final data = response.data;
      final message = data is Map ? data['error']?.toString() : null;
      throw StateError(message ?? 'Could not stop the live broadcast.');
    }
  }

  Future<void> endSession(String sessionId) async {
    final userId = currentUserId;
    if (userId == null) {
      throw const AuthException('Sign in to end a live session.');
    }

    final current = await _client
        .from('developer_sessions')
        .select('id,status')
        .eq('id', sessionId)
        .eq('host_id', userId)
        .maybeSingle();
    if (current == null) {
      throw StateError('Only the session host can end this live session.');
    }

    // Stop the independent LiveKit HLS egress as well as the room itself.
    // The Edge Function is idempotent and marks the broadcast ended even if
    // the egress process has already stopped.
    await stopLiveBroadcast(sessionId: sessionId);

    final endedAt = DateTime.now().toUtc().toIso8601String();
    final updated = await _client
        .from('developer_sessions')
        .update({
          'status': 'ended',
          'broadcast_status': 'ended',
          'broadcast_ended_at': endedAt,
          'playback_url': null,
          'ended_at': endedAt,
        })
        .eq('id', sessionId)
        .eq('host_id', userId)
        .select('id')
        .maybeSingle();

    if (updated != null) return;

    // A realtime update or a repeated tap may have ended the session first.
    // Treat that as success, but never report success for a missing/no-op row.
    final latest = await _client
        .from('developer_sessions')
        .select('status')
        .eq('id', sessionId)
        .eq('host_id', userId)
        .maybeSingle();
    if (latest?['status'] != 'ended') {
      throw StateError('HelloDev could not confirm that the live session ended.');
    }
  }
}
