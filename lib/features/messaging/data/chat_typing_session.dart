import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// A short-lived Presence channel scoped to one conversation.
///
/// Call [setTyping] only when the typing state changes; Presence is not meant
/// to be updated on every keystroke.
class ChatTypingSession {
  ChatTypingSession({
    required SupabaseClient client,
    required this.conversationId,
    required this.userId,
  }) : _client = client {
    _channel = _client.channel(
      'chat-typing-$conversationId',
      opts: RealtimeChannelConfig(key: userId),
    );
  }

  final SupabaseClient _client;
  final String conversationId;
  final String userId;
  final StreamController<Set<String>> _controller =
      StreamController<Set<String>>.broadcast();

  late final RealtimeChannel _channel;
  bool _disposed = false;

  Set<String> _latestTypingUsers = const {};

  Stream<Set<String>> get stream async* {
    yield _latestTypingUsers;
    yield* _controller.stream;
  }

  void connect() {
    _channel
        .onPresenceSync((_) => _emitTypingUsers())
        .onPresenceJoin((_) => _emitTypingUsers())
        .onPresenceLeave((_) => _emitTypingUsers())
        .subscribe((status, error) async {
          if (status != RealtimeSubscribeStatus.subscribed || _disposed) return;
          await _channel.track({
            'user_id': userId,
            'typing': false,
          });
        });
  }

  Future<void> setTyping(bool isTyping) async {
    if (_disposed) return;
    try {
      await _channel.track({
        'user_id': userId,
        'typing': isTyping,
      });
    } catch (_) {
      // A temporary socket reconnect should not block message sending.
    }
  }

  void _emitTypingUsers() {
    if (_disposed || _controller.isClosed) return;

    final typingUsers = <String>{};
    for (final clientState in _channel.presenceState()) {
      for (final presence in clientState.presences) {
        final payload = presence.payload;
        final otherUserId = payload['user_id'];
        if (payload['typing'] == true &&
            otherUserId is String &&
            otherUserId != userId) {
          typingUsers.add(otherUserId);
        }
      }
    }
    _latestTypingUsers = typingUsers;
    _controller.add(typingUsers);
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await _channel.untrack();
    } catch (_) {
      // The server may already have removed the Presence client.
    }
    await _client.removeChannel(_channel);
    await _controller.close();
  }
}
