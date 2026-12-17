import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/chat_models.dart';

class MessagingRepository {
  MessagingRepository(this._client);

  final SupabaseClient _client;

  String? get currentUserId => _client.auth.currentUser?.id;
  String? get _userId => currentUserId;

  Future<List<ChatConversation>> fetchConversations() async {
    final userId = _userId;
    if (userId == null) return const [];

    final rows = await _client
        .from('conversation_members')
        .select(
          'conversation_id, last_read_at, '
          'conversation:conversations!inner('
          'id, conversation_type, title, created_by, last_message_at)',
        )
        .eq('user_id', userId)
        .eq('is_archived', false);

    final result = await Future.wait(
      rows.map((rawRow) async {
        final row = Map<String, dynamic>.from(rawRow);
        final rawConversation = row['conversation'];
        final conversation = rawConversation is Map
            ? Map<String, dynamic>.from(rawConversation)
            : const <String, dynamic>{};
        final conversationId = conversation['id'] as String;

        final memberRows = await _client
            .from('conversation_members')
            .select(
              'user_id, member_role, '
              'profile:profiles!conversation_members_user_id_fkey('
              'username, display_name, avatar_url)',
            )
            .eq('conversation_id', conversationId)
            .order('joined_at');

        final members = memberRows
            .map(
              (item) =>
                  ChatParticipant.fromMap(Map<String, dynamic>.from(item)),
            )
            .toList(growable: false);

        final latestRows = await _client
            .from('messages')
            .select('body, message_type, sender_id, created_at')
            .eq('conversation_id', conversationId)
            .order('created_at', ascending: false)
            .limit(1);

        final latest = latestRows.isEmpty
            ? null
            : Map<String, dynamic>.from(latestRows.first);
        final lastReadAt = DateTime.tryParse(
          row['last_read_at'] as String? ?? '',
        );
        final lastMessageAt = DateTime.tryParse(
          latest?['created_at'] as String? ??
              conversation['last_message_at'] as String? ??
              '',
        )?.toLocal();
        final latestSender = latest?['sender_id'] as String?;
        final hasUnread =
            latest != null &&
            latestSender != userId &&
            (lastReadAt == null ||
                DateTime.parse(
                  latest['created_at'] as String,
                ).isAfter(lastReadAt.toUtc()));

        final otherMembers = members.where((member) => member.userId != userId);
        final displayTitle =
            conversation['title'] as String? ??
            (otherMembers.isEmpty
                ? 'Conversation'
                : otherMembers.map((member) => member.displayName).join(', '));
        final messageBody = latest?['body'] as String? ?? '';
        final messageType = latest?['message_type'] as String? ?? 'text';
        final preview = latest == null
            ? 'Start the conversation'
            : messageBody.isNotEmpty
            ? messageBody
            : switch (messageType) {
                'image' => 'Photo',
                'video' => 'Video',
                'file' => 'Attachment',
                _ => 'New message',
              };

        return ChatConversation(
          id: conversationId,
          type: conversation['conversation_type'] as String? ?? 'direct',
          title: displayTitle,
          createdBy: conversation['created_by'] as String,
          members: members,
          lastMessagePreview: preview,
          lastMessageAt: lastMessageAt,
          hasUnread: hasUnread,
        );
      }),
    );

    result.sort((a, b) {
      final aDate = a.lastMessageAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bDate = b.lastMessageAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bDate.compareTo(aDate);
    });

    return result;
  }

  Future<String> createConversation({
    required List<String> participantIds,
    String? title,
  }) async {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in before starting a conversation.');
    }

    final participants = <String>{userId, ...participantIds}.toList()..sort();
    if (participants.length < 2) {
      throw ArgumentError('Choose at least one other developer.');
    }

    final isGroup = participants.length > 2;
    if (isGroup && (title == null || title.trim().isEmpty)) {
      throw ArgumentError('Give your group a name.');
    }

    final directKey = isGroup ? null : 'direct:${participants.join(':')}';
    if (directKey != null) {
      final existing = await _client
          .from('conversations')
          .select('id')
          .eq('direct_key', directKey)
          .maybeSingle();
      if (existing != null) return existing['id'] as String;
    }

    final row = await _client
        .from('conversations')
        .insert({
          'conversation_type': isGroup ? 'group' : 'direct',
          'title': isGroup ? title!.trim() : null,
          'direct_key': directKey,
          'created_by': userId,
        })
        .select('id')
        .single();

    final conversationId = row['id'] as String;
    try {
      await _client.from('conversation_members').insert([
        for (final participantId in participants)
          {
            'conversation_id': conversationId,
            'user_id': participantId,
            'member_role': participantId == userId ? 'admin' : 'member',
          },
      ]);
    } catch (_) {
      await _client.from('conversations').delete().eq('id', conversationId);
      rethrow;
    }

    return conversationId;
  }

  Future<List<ChatMessage>> fetchMessages(String conversationId) async {
    final rows = await _client
        .from('messages')
        .select(
          'id, conversation_id, sender_id, body, message_type, created_at, deleted_at, '
          'sender:profiles!messages_sender_id_fkey('
          'username, display_name, avatar_url)',
        )
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: true)
        .limit(200);

    return rows
        .map((row) => ChatMessage.fromMap(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  Stream<List<ChatMessage>> watchMessages(String conversationId) {
    final controller = StreamController<List<ChatMessage>>();
    Future<void> refresh() async {
      try {
        controller.add(await fetchMessages(conversationId));
      } catch (error, stackTrace) {
        if (!controller.isClosed) controller.addError(error, stackTrace);
      }
    }

    final channel = _client
        .channel('conversation-messages-$conversationId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: conversationId,
          ),
          callback: (payload) => unawaited(refresh()),
        )
        .subscribe();

    unawaited(refresh());
    controller.onCancel = () async {
      await _client.removeChannel(channel);
      await controller.close();
    };

    return controller.stream;
  }

  Future<void> sendTextMessage({
    required String conversationId,
    required String body,
  }) async {
    final userId = _userId;
    final trimmed = body.trim();
    if (userId == null) throw const AuthException('Sign in to send messages.');
    if (trimmed.isEmpty || trimmed.length > 4000) {
      throw ArgumentError('Messages must contain 1–4000 characters.');
    }

    await _client.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': userId,
      'message_type': 'text',
      'body': trimmed,
    });
  }

  Future<void> markConversationRead(String conversationId) async {
    final userId = _userId;
    if (userId == null) return;

    await _client
        .from('conversation_members')
        .update({'last_read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('conversation_id', conversationId)
        .eq('user_id', userId);
  }

  Future<void> archiveConversation(String conversationId) async {
    final userId = _userId;
    if (userId == null) return;

    await _client
        .from('conversation_members')
        .update({'is_archived': true})
        .eq('conversation_id', conversationId)
        .eq('user_id', userId);
  }
}
