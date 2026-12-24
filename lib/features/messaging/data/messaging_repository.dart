import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/chat_models.dart';
import '../presentation/chat_video_controller.dart';
import 'chat_typing_session.dart';
import 'e2ee/signal_e2ee_client.dart';

class MessagingRepository {
  MessagingRepository(this._client);

  final SupabaseClient _client;
  final Map<String, ({String url, DateTime expiresAt})> _signedMediaUrls = {};

  static const _mediaBucket = 'hellodev-media';

  Future<String?> _signedMediaUrl(String path) async {
    final cached = _signedMediaUrls[path];
    if (cached != null &&
        cached.expiresAt.isAfter(
          DateTime.now().add(const Duration(minutes: 2)),
        )) {
      return cached.url;
    }

    try {
      final url = await _client.storage
          .from(_mediaBucket)
          .createSignedUrl(path, 3600);
      _signedMediaUrls[path] = (
        url: url,
        expiresAt: DateTime.now().add(const Duration(minutes: 55)),
      );
      return url;
    } catch (_) {
      return null;
    }
  }

  String? get currentUserId => _client.auth.currentUser?.id;
  String? get _userId => currentUserId;

  ChatTypingSession? createTypingSession(String conversationId) {
    final userId = _userId;
    if (userId == null) return null;
    return ChatTypingSession(
      client: _client,
      conversationId: conversationId,
      userId: userId,
    );
  }

  Future<List<ChatConversation>> fetchConversations() async {
    final userId = _userId;
    if (userId == null) return const [];

    // Register this installation while the user opens the inbox, not only
    // after their first outgoing message. That lets other members discover a
    // recipient's public pre-key bundle before sending an encrypted message.
    try {
      await SignalE2eeClient.open(_client);
    } catch (_) {
      // Preserve inbox access if secure storage or device registration is
      // temporarily unavailable. The compatibility send path is separately
      // gated by the database to legacy conversations with missing devices.
    }

    final rows = await _client
        .from('conversation_members')
        .select(
          'conversation_id, last_read_at, muted_until, is_archived, member_role, '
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
            .select('body, message_type, sender_id, created_at, deleted_at, is_encrypted')
            .eq('conversation_id', conversationId)
            .order('created_at', ascending: false)
            .limit(1);

        final latest = latestRows.isEmpty
            ? null
            : Map<String, dynamic>.from(latestRows.first);
        final lastMessageAt = DateTime.tryParse(
          latest?['created_at'] as String? ??
              conversation['last_message_at'] as String? ??
              '',
        )?.toLocal();
        final unreadRows = await _client
            .from('message_receipts')
            .select(
              'message_id, message:messages!inner(conversation_id, sender_id)',
            )
            .eq('user_id', userId)
            .eq('message.conversation_id', conversationId)
            .neq('message.sender_id', userId)
            .isFilter('read_at', null)
            .limit(1);
        final hasUnread = unreadRows.isNotEmpty;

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
            : latest['deleted_at'] != null
            ? 'Message deleted'
            : latest['is_encrypted'] == true
            ? '🔒 Encrypted message'
            : messageBody.isNotEmpty
            ? messageBody
            : switch (messageType) {
                'image' => 'Photo',
                'video' => 'Video',
                'file' => 'Attachment',
                _ => 'New message',
              };

        final mutedUntil = DateTime.tryParse(
          row['muted_until'] as String? ?? '',
        );

        return ChatConversation(
          id: conversationId,
          type: conversation['conversation_type'] as String? ?? 'direct',
          title: displayTitle,
          createdBy: conversation['created_by'] as String,
          members: members,
          lastMessagePreview: preview,
          lastMessageAt: lastMessageAt,
          hasUnread: hasUnread,
          currentUserRole: row['member_role'] as String? ?? 'member',
          isMuted: mutedUntil != null && mutedUntil.isAfter(DateTime.now()),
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
    if (participants.length > 50) {
      throw ArgumentError('A conversation can have at most 50 members.');
    }

    final isGroup = participants.length > 2;
    if (isGroup && (title == null || title.trim().isEmpty)) {
      throw ArgumentError('Give your group a name.');
    }

    final conversationId = await _client.rpc<String>(
      'create_conversation',
      params: {
        'p_participant_ids': participants,
        'p_title': isGroup ? title!.trim() : null,
      },
    );
    return conversationId;
  }

  Future<List<ChatMessage>> fetchMessages(String conversationId) async {
    final rows = await _client
        .from('messages')
        .select(
          'id, conversation_id, sender_id, body, message_type, media_path, '
          'created_at, deleted_at, is_encrypted, '
          'sender:profiles!messages_sender_id_fkey('
          'username, display_name, avatar_url)',
        )
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: false)
        .limit(200);

    if (rows.isEmpty) return const [];

    final rawMessages = rows
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false)
        .reversed
        .toList(growable: false);
    final messageIds = rawMessages.map((row) => row['id'] as String).toList();
    final encryptedMessageIds = rawMessages
        .where((row) => row['is_encrypted'] == true)
        .map((row) => row['id'] as String)
        .toList(growable: false);

    SignalE2eeClient? e2eeClient;
    final ciphertextByMessage = <String, Map<String, dynamic>>{};
    if (encryptedMessageIds.isNotEmpty) {
      try {
        e2eeClient = await SignalE2eeClient.open(_client);
        final ciphertextRows = await _client
            .from('message_ciphertexts')
            .select(
              'message_id, sender_user_id, sender_protocol_device_id, '
              'message_type, ciphertext',
            )
            .eq('recipient_device_id', e2eeClient.registration.deviceId)
            .inFilter('message_id', encryptedMessageIds);
        for (final ciphertextRow in ciphertextRows) {
          final item = Map<String, dynamic>.from(ciphertextRow);
          ciphertextByMessage[item['message_id'] as String] = item;
        }
      } catch (_) {
        // Do not fall back to plaintext. Encrypted rows remain locked on
        // platforms without the durable local Signal store.
        e2eeClient = null;
      }
    }

    final results = await Future.wait([
      _client
          .from('message_receipts')
          .select('message_id, user_id, delivered_at, read_at')
          .inFilter('message_id', messageIds),
      _client
          .from('message_reactions')
          .select('message_id, user_id, reaction')
          .inFilter('message_id', messageIds),
    ]);

    final receiptRows = results[0];
    final reactionRows = results[1];
    final receiptsByMessage = <String, List<Map<String, dynamic>>>{};
    for (final row in receiptRows) {
      final item = Map<String, dynamic>.from(row);
      (receiptsByMessage[item['message_id'] as String] ??= []).add(item);
    }

    final reactionsByMessage = <String, Map<String, int>>{};
    final myReactionByMessage = <String, String>{};
    final currentUserId = _userId;
    for (final row in reactionRows) {
      final item = Map<String, dynamic>.from(row);
      final messageId = item['message_id'] as String;
      final reaction = item['reaction'] as String;
      final counts = reactionsByMessage.putIfAbsent(
        messageId,
        () => <String, int>{},
      );
      counts[reaction] = (counts[reaction] ?? 0) + 1;
      if (item['user_id'] == currentUserId) {
        myReactionByMessage[messageId] = reaction;
      }
    }

    return Future.wait(
      rawMessages.map((rawRow) async {
        final row = Map<String, dynamic>.from(rawRow);
        final id = row['id'] as String;
        final receipts = receiptsByMessage[id] ?? const [];
        Uint8List? mediaBytes;
        String? mediaLocalPath;

        if (row['is_encrypted'] == true) {
          if (row['deleted_at'] != null) {
            try {
              await e2eeClient?.store.deleteLocalMessage(id);
            } catch (_) {
              // A failed local cache cleanup must not reveal old plaintext.
            }
            row['body'] = 'Message deleted';
            row['message_type'] = 'text';
            row['media_path'] = null;
          } else if (e2eeClient != null) {
            final ciphertext = ciphertextByMessage[id];
            try {
              final payload = await e2eeClient.decodeMessagePayload(
                messageId: id,
                conversationId: conversationId,
                senderUserId: ciphertext?['sender_user_id'] as String?,
                senderProtocolDeviceId:
                    ciphertext?['sender_protocol_device_id'] as int?,
                messageType: ciphertext?['message_type'] as int?,
                ciphertext: ciphertext?['ciphertext'] as String?,
              );
              if (payload == null) {
                row['body'] =
                    'This encrypted message is not available on this device.';
                row['message_type'] = 'text';
                row['media_path'] = null;
              } else {
                final contentType =
                    payload['content_type'] as String? ?? 'text';
                row['body'] = payload['body'] as String? ?? '';
                row['message_type'] = contentType;
                if (contentType != 'image' && contentType != 'video') {
                  row['media_path'] = null;
                }

                if ((contentType == 'image' || contentType == 'video') &&
                    row['media_path'] is String) {
                  final encryptedMedia = await _client.storage
                      .from(_mediaBucket)
                      .download(row['media_path'] as String);
                  final decryptedMedia = await e2eeClient.decryptMediaPayload(
                    conversationId: conversationId,
                    payload: payload,
                    encryptedBytes: encryptedMedia,
                  );

                  if (contentType == 'image') {
                    mediaBytes = decryptedMedia;
                  } else {
                    final mimeType = payload['mime_type'] as String? ?? '';
                    final extension = switch (mimeType) {
                      'video/mp4' => 'mp4',
                      'video/quicktime' => 'mov',
                      'video/webm' => 'webm',
                      _ => 'mp4',
                    };
                    try {
                      mediaLocalPath = await writeDecryptedChatVideoFile(
                        messageId: id,
                        extension: extension,
                        bytes: decryptedMedia,
                      );
                    } finally {
                      decryptedMedia.fillRange(0, decryptedMedia.length, 0);
                    }
                  }
                }
              }
            } catch (_) {
              row['body'] =
                  'Unable to decrypt this message or attachment. Verify the contact key and try again.';
              row['message_type'] = 'text';
              row['media_path'] = null;
              mediaBytes = null;
              mediaLocalPath = null;
            }
          } else {
            row['body'] = 'Encrypted messages require a secure mobile client.';
            row['message_type'] = 'text';
            row['media_path'] = null;
          }
        }

        final mediaPath = row['media_path'] as String?;
        final isEncryptedMedia = row['is_encrypted'] == true &&
            (row['message_type'] == 'image' || row['message_type'] == 'video');
        final mediaUrl = row['deleted_at'] != null ||
                isEncryptedMedia ||
                mediaPath == null ||
                mediaPath.isEmpty
            ? null
            : await _signedMediaUrl(mediaPath);

        return ChatMessage.fromMap(
          row,
          mediaUrl: mediaUrl,
          mediaBytes: mediaBytes,
          mediaLocalPath: mediaLocalPath,
          reactionCounts: reactionsByMessage[id] ?? const <String, int>{},
          myReaction: myReactionByMessage[id],
          deliveredCount: receipts
              .where((receipt) => receipt['delivered_at'] != null)
              .length,
          readCount: receipts
              .where((receipt) => receipt['read_at'] != null)
              .length,
          recipientCount: receipts.length,
        );
      }),
    );
  }

  Stream<List<ChatMessage>> watchMessages(String conversationId) {
    final controller = StreamController<List<ChatMessage>>();
    final watchedMessageIds = <String>{};

    Future<void> refresh() async {
      try {
        final items = await fetchMessages(conversationId);
        watchedMessageIds
          ..clear()
          ..addAll(items.map((message) => message.id));
        if (!controller.isClosed) controller.add(items);
      } catch (error, stackTrace) {
        if (!controller.isClosed) controller.addError(error, stackTrace);
      }
    }

    void refreshForVisibleMessage(dynamic payload) {
      final newRecord = payload.newRecord;
      final oldRecord = payload.oldRecord;
      final newMessageId = newRecord is Map ? newRecord['message_id'] : null;
      final oldMessageId = oldRecord is Map ? oldRecord['message_id'] : null;
      final messageId = newMessageId ?? oldMessageId;
      if (messageId is String && watchedMessageIds.contains(messageId)) {
        unawaited(refresh());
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
          callback: (_) => unawaited(refresh()),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'message_reactions',
          callback: refreshForVisibleMessage,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'message_receipts',
          callback: refreshForVisibleMessage,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'message_user_deletions',
          callback: refreshForVisibleMessage,
        )
        .subscribe();

    unawaited(refresh());
    controller.onCancel = () async {
      await _client.removeChannel(channel);
      await controller.close();
    };

    return controller.stream;
  }

  /// Sends E2EE when every conversation member has an active Signal device.
  /// If any member is still on a legacy build, it sends a clearly unencrypted
  /// compatibility message. Database RLS independently enforces this downgrade.
  Future<bool> sendTextMessage({
    required String conversationId,
    required String body,
  }) async {
    final userId = _userId;
    final trimmed = body.trim();
    if (userId == null) throw const AuthException('Sign in to send messages.');
    if (trimmed.isEmpty || trimmed.length > 4000) {
      throw ArgumentError('Messages must contain 1–4000 characters.');
    }

    final e2ee = await SignalE2eeClient.open(_client);
    if (!await e2ee.hasCompleteConversationDeviceCoverage(conversationId)) {
      await _insertCompatibilityPlaintextMessage(
        conversationId: conversationId,
        messageType: 'text',
        body: trimmed,
      );
      return false;
    }

    try {
      await e2ee.sendEncryptedText(
        conversationId: conversationId,
        text: trimmed,
      );
      return true;
    } catch (error) {
      if (!_isMissingConversationDeviceError(error)) rethrow;
      await _insertCompatibilityPlaintextMessage(
        conversationId: conversationId,
        messageType: 'text',
        body: trimmed,
      );
      return false;
    }
  }

  /// Reports the current conversation's encryption capability for the UI.
  Future<bool> isEndToEndEncryptionReady(String conversationId) async {
    final e2ee = await SignalE2eeClient.open(_client);
    return e2ee.hasCompleteConversationDeviceCoverage(conversationId);
  }

  bool _isMissingConversationDeviceError(Object error) {
    return error.toString().contains(
      'Every conversation member needs an active encrypted messaging device',
    );
  }

  Future<void> _insertCompatibilityPlaintextMessage({
    required String conversationId,
    required String messageType,
    String body = '',
    String? mediaPath,
  }) async {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in to send messages.');
    }
    if (messageType == 'encrypted' ||
        (body.trim().isEmpty && mediaPath == null) ||
        body.length > 4000) {
      throw ArgumentError('The compatibility message payload is invalid.');
    }

    await _client.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': userId,
      'message_type': messageType,
      'body': body,
      'media_path': mediaPath,
      'is_encrypted': false,
    });
  }

  Future<void> _sendCompatibilityPlaintextMedia({
    required String conversationId,
    required XFile file,
    required String mimeType,
    required String contentType,
    required String caption,
  }) async {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in to send media.');
    }

    final extension = switch (mimeType) {
      'image/jpeg' => 'jpg',
      'image/png' => 'png',
      'image/webp' => 'webp',
      'image/gif' => 'gif',
      'video/mp4' => 'mp4',
      'video/quicktime' => 'mov',
      'video/webm' => 'webm',
      _ => throw ArgumentError('This image or video format is not supported.'),
    };
    final storagePath =
        '$userId/chat/$conversationId/legacy-${_secureRandomToken()}.$extension';
    final bytes = await file.readAsBytes();

    try {
      await _client.storage.from(_mediaBucket).uploadBinary(
        storagePath,
        bytes,
        fileOptions: FileOptions(
          contentType: mimeType,
          upsert: false,
        ),
      );
      await _insertCompatibilityPlaintextMessage(
        conversationId: conversationId,
        messageType: contentType,
        body: caption.trim(),
        mediaPath: storagePath,
      );
    } catch (_) {
      try {
        await _client.storage.from(_mediaBucket).remove([storagePath]);
      } catch (_) {
        // Keep the original send failure; an orphan cleanup can be retried.
      }
      rethrow;
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  static String _secureRandomToken() {
    final random = math.Random.secure();
    return List.generate(
      24,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
  }

  /// Sends encrypted attachments when all participants have current secure
  /// devices. Otherwise, preserves old-client compatibility with a plaintext
  /// storage object and a message row that is explicitly marked unencrypted.
  Future<bool> sendMediaMessage({
    required String conversationId,
    required XFile file,
    String caption = '',
  }) async {
    if (_userId == null) {
      throw const AuthException('Sign in to send media.');
    }

    final size = await file.length();
    if (size == 0 || size > 40 * 1024 * 1024) {
      throw ArgumentError('Choose a non-empty image or video under 40 MB.');
    }

    final extension = file.path.split('.').last.toLowerCase();
    final mimeType =
        file.mimeType ??
        switch (extension) {
          'jpg' || 'jpeg' => 'image/jpeg',
          'png' => 'image/png',
          'webp' => 'image/webp',
          'gif' => 'image/gif',
          'mp4' => 'video/mp4',
          'mov' => 'video/quicktime',
          'webm' => 'video/webm',
          _ => '',
        };
    const supportedMimeTypes = {
      'image/jpeg',
      'image/png',
      'image/webp',
      'image/gif',
      'video/mp4',
      'video/quicktime',
      'video/webm',
    };
    if (!supportedMimeTypes.contains(mimeType)) {
      throw ArgumentError('This image or video format is not supported.');
    }

    final contentType = mimeType.startsWith('video/') ? 'video' : 'image';
    final e2ee = await SignalE2eeClient.open(_client);
    if (!await e2ee.hasCompleteConversationDeviceCoverage(conversationId)) {
      await _sendCompatibilityPlaintextMedia(
        conversationId: conversationId,
        file: file,
        mimeType: mimeType,
        contentType: contentType,
        caption: caption,
      );
      return false;
    }

    try {
      await e2ee.sendEncryptedMedia(
        conversationId: conversationId,
        fileBytes: await file.readAsBytes(),
        contentType: contentType,
        mimeType: mimeType,
        fileName: file.name,
        caption: caption,
      );
      return true;
    } catch (error) {
      if (!_isMissingConversationDeviceError(error)) rethrow;
      await _sendCompatibilityPlaintextMedia(
        conversationId: conversationId,
        file: file,
        mimeType: mimeType,
        contentType: contentType,
        caption: caption,
      );
      return false;
    }
  }

  Future<void> markConversationRead(String conversationId) async {
    if (_userId == null) return;

    // An empty list tells the database to mark every unread receipt in this
    // conversation, including messages older than the current 200-message page.
    await _client.rpc<void>(
      'mark_conversation_read',
      params: {
        'p_conversation_id': conversationId,
        'p_message_ids': const <String>[],
      },
    );
  }

  Future<void> deleteMessageForMe(String messageId) async {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in before deleting messages.');
    }

    await _client.from('message_user_deletions').upsert(
      {
        'message_id': messageId,
        'user_id': userId,
      },
      onConflict: 'message_id,user_id',
      ignoreDuplicates: true,
    );
    try {
      final e2ee = await SignalE2eeClient.open(_client);
      await e2ee.store.deleteLocalMessage(messageId);
    } catch (_) {
      // The server-side hide remains authoritative if the local cache is absent.
    }
  }

  Future<void> deleteMessageForEveryone(String messageId) async {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in before deleting messages.');
    }

    final message = await _client
        .from('messages')
        .select('media_path')
        .eq('id', messageId)
        .eq('sender_id', userId)
        .maybeSingle();
    final mediaPath = message?['media_path'] as String?;

    final deleted = await _client.rpc<bool>(
      'delete_message_for_everyone',
      params: {'p_message_id': messageId},
    );
    if (deleted != true) {
      throw StateError('Only the sender can delete this message for everyone.');
    }
    try {
      final e2ee = await SignalE2eeClient.open(_client);
      await e2ee.store.deleteLocalMessage(messageId);
    } catch (_) {
      // The remote delete is already committed.
    }

    if (mediaPath != null && mediaPath.isNotEmpty) {
      try {
        await _client.storage.from(_mediaBucket).remove([mediaPath]);
      } catch (_) {
        // The database row is already redacted; a storage cleanup retry is safe.
      }
    }
  }

  Future<void> blockUser(String targetUserId) async {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in before blocking an account.');
    }
    if (targetUserId == userId) {
      throw ArgumentError('You cannot block your own account.');
    }

    await _client.from('user_blocks').insert({
      'blocker_id': userId,
      'blocked_id': targetUserId,
    });
  }

  Future<void> toggleMessageReaction({
    required String messageId,
    required String reaction,
  }) async {
    final userId = _userId;
    if (userId == null) throw const AuthException('Sign in to react.');
    const allowed = {'👍', '❤️', '😂', '🔥', '🎉', '👀'};
    if (!allowed.contains(reaction)) {
      throw ArgumentError('Choose a supported reaction.');
    }

    final existing = await _client
        .from('message_reactions')
        .select('reaction')
        .eq('message_id', messageId)
        .eq('user_id', userId)
        .maybeSingle();

    if (existing?['reaction'] == reaction) {
      await _client
          .from('message_reactions')
          .delete()
          .eq('message_id', messageId)
          .eq('user_id', userId);
      return;
    }

    if (existing != null) {
      await _client
          .from('message_reactions')
          .delete()
          .eq('message_id', messageId)
          .eq('user_id', userId);
    }

    await _client.from('message_reactions').insert({
      'message_id': messageId,
      'user_id': userId,
      'reaction': reaction,
    });
  }

  Future<void> reportMessage({
    required String messageId,
    required String reason,
    String details = '',
  }) async {
    final userId = _userId;
    if (userId == null) throw const AuthException('Sign in to report content.');
    const allowedReasons = {
      'spam',
      'harassment',
      'hate',
      'misinformation',
      'copyright',
      'other',
    };
    if (!allowedReasons.contains(reason)) {
      throw ArgumentError('Choose a valid report reason.');
    }

    await _client.from('content_reports').insert({
      'reporter_id': userId,
      'target_type': 'message',
      'target_id': messageId,
      'reason': reason,
      'details': details.trim(),
    });
  }

  Future<void> renameGroup({
    required String conversationId,
    required String title,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty || trimmed.length > 80) {
      throw ArgumentError('Group names must contain 1–80 characters.');
    }
    await _client
        .from('conversations')
        .update({'title': trimmed})
        .eq('id', conversationId);
  }

  Future<void> addConversationMembers({
    required String conversationId,
    required List<String> userIds,
  }) async {
    final ids = userIds.toSet().toList(growable: false);
    if (ids.isEmpty) return;
    await _client.from('conversation_members').insert([
      for (final id in ids)
        {
          'conversation_id': conversationId,
          'user_id': id,
          'member_role': 'member',
        },
    ]);
  }

  Future<void> removeConversationMember({
    required String conversationId,
    required String userId,
  }) async {
    await _client
        .from('conversation_members')
        .delete()
        .eq('conversation_id', conversationId)
        .eq('user_id', userId);
  }

  Future<void> leaveConversation(String conversationId) async {
    final userId = _userId;
    if (userId == null) return;

    final ownMembership = await _client
        .from('conversation_members')
        .select('member_role')
        .eq('conversation_id', conversationId)
        .eq('user_id', userId)
        .maybeSingle();
    if (ownMembership == null) {
      throw const AuthException('You are no longer a member of this group.');
    }

    if (ownMembership['member_role'] == 'admin') {
      final otherMembers = await _client
          .from('conversation_members')
          .select('user_id')
          .eq('conversation_id', conversationId)
          .neq('user_id', userId)
          .order('joined_at')
          .limit(1);
      if (otherMembers.isNotEmpty) {
        final nextAdminId = otherMembers.first['user_id'] as String;
        await _client.from('conversation_admin_handoffs').insert({
          'conversation_id': conversationId,
          'from_user_id': userId,
          'to_user_id': nextAdminId,
        });
      }
    }

    await removeConversationMember(
      conversationId: conversationId,
      userId: userId,
    );
  }

  Future<void> muteConversation(
    String conversationId, {
    required DateTime? mutedUntil,
  }) async {
    final userId = _userId;
    if (userId == null) return;
    await _client
        .from('conversation_members')
        .update({'muted_until': mutedUntil?.toUtc().toIso8601String()})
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
