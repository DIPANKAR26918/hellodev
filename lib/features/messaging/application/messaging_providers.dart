import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/providers/supabase_client_provider.dart';
import '../data/chat_typing_session.dart';
import '../data/messaging_repository.dart';
import '../domain/chat_models.dart';

final messagingRepositoryProvider = Provider<MessagingRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : MessagingRepository(client);
});

final conversationsProvider = FutureProvider<List<ChatConversation>>((
  ref,
) async {
  final repository = ref.watch(messagingRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchConversations();
});


/// Keeps the inbox fresh while it is open. The database still enforces row
/// visibility; this channel only asks Riverpod to re-fetch the RLS-filtered
/// inbox after relevant changes.
final inboxRealtimeProvider = Provider.autoDispose<void>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final userId = client?.auth.currentUser?.id;
  if (client == null || userId == null) return;

  Timer? refreshTimer;
  void scheduleRefresh() {
    refreshTimer?.cancel();
    refreshTimer = Timer(const Duration(milliseconds: 220), () {
      ref.invalidate(conversationsProvider);
    });
  }

  final channel = client
      .channel('inbox-updates-$userId')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'messages',
        callback: (_) => scheduleRefresh(),
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'conversations',
        callback: (_) => scheduleRefresh(),
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'conversation_members',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: userId,
        ),
        callback: (_) => scheduleRefresh(),
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'user_blocks',
        callback: (_) => scheduleRefresh(),
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'message_user_deletions',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: userId,
        ),
        callback: (_) => scheduleRefresh(),
      )
      .subscribe();

  ref.onDispose(() {
    refreshTimer?.cancel();
    unawaited(client.removeChannel(channel));
  });
});

final conversationMessagesProvider =
    StreamProvider.family<List<ChatMessage>, String>((ref, conversationId) {
      final repository = ref.watch(messagingRepositoryProvider);
      if (repository == null) return const Stream.empty();
      return repository.watchMessages(conversationId);
    });

final chatTypingSessionProvider = Provider.autoDispose
    .family<ChatTypingSession?, String>((ref, conversationId) {
      final repository = ref.watch(messagingRepositoryProvider);
      final session = repository?.createTypingSession(conversationId);
      if (session == null) return null;
      session.connect();
      ref.onDispose(() => unawaited(session.dispose()));
      return session;
    });
