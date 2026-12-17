import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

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
