import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/providers/supabase_client_provider.dart';
import '../data/chat_typing_session.dart';
import '../data/e2ee/signal_e2ee_client.dart';
import '../data/messaging_repository.dart';
import '../domain/chat_models.dart';

/// Registers this installation with the Signal pre-key directory as soon
/// as an authenticated developer opens HelloDev. Without this, the first
/// sender cannot encrypt to a recipient who has never opened a chat thread.
final signalDeviceRegistrationProvider = Provider<void>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null || kIsWeb) return;

  String? activeUserId = client.auth.currentUser?.id;

  void registerCurrentDevice(String? userId) {
    if (userId == null) return;
    unawaited(
      SignalE2eeClient.open(client).then<void>(
        (_) {},
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('HelloDev Signal device registration failed: $error');
          // Registration is best-effort at app startup. Messaging retries
          // registration when the inbox or composer is opened.
        },
      ),
    );
  }

  registerCurrentDevice(activeUserId);
  final authSubscription = client.auth.onAuthStateChange.listen((event) {
    final nextUserId = event.session?.user.id;
    if (nextUserId == activeUserId) return;

    final previousUserId = activeUserId;
    activeUserId = nextUserId;
    if (previousUserId != null) {
      unawaited(SignalE2eeClient.closeForUser(previousUserId));
    }
    registerCurrentDevice(nextUserId);
  });

  ref.onDispose(() => unawaited(authSubscription.cancel()));
});

final messagingRepositoryProvider = Provider<MessagingRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : MessagingRepository(client);
});

final conversationsProvider = FutureProvider<List<ChatConversation>>((
  ref,
) async {
  final repository = ref.watch(messagingRepositoryProvider);
  if (repository == null) return const [];
  // Device registration runs best-effort at app startup and again inside
  // the repository's inbox fetch. A secure-store/network failure must not
  // turn an otherwise readable inbox into a failed FutureProvider.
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
        event: PostgresChangeEvent.all,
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

/// Resolves whether every member can receive Signal-encrypted messages.
final conversationEncryptionAvailabilityProvider =
    FutureProvider.autoDispose.family<bool, String>((ref, conversationId) async {
      final repository = ref.watch(messagingRepositoryProvider);
      if (repository == null) return false;

      // Re-check while the conversation remains open so the banner changes
      // after another participant installs and opens an updated build.
      final refreshTimer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => ref.invalidateSelf(),
      );
      ref.onDispose(refreshTimer.cancel);

      return repository.isEndToEndEncryptionReady(conversationId);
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
