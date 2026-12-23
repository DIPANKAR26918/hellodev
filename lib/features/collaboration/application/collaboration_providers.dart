import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/supabase_client_provider.dart';
import '../data/collaboration_repository.dart';
import '../domain/developer_session.dart';

final collaborationRepositoryProvider = Provider<CollaborationRepository?>(
  (ref) {
    final client = ref.watch(supabaseClientProvider);
    return client == null ? null : CollaborationRepository(client);
  },
);

final developerLiveSessionsProvider =
    FutureProvider<List<DeveloperSession>>((ref) async {
  final repository = ref.watch(collaborationRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchLiveSessions();
});

final developerSessionParticipantsProvider =
    StreamProvider.family<List<DeveloperSessionParticipant>, String>((
      ref,
      sessionId,
    ) {
      final repository = ref.watch(collaborationRepositoryProvider);
      if (repository == null) {
        return const Stream<List<DeveloperSessionParticipant>>.empty();
      }
      return repository.watchParticipants(sessionId).asyncMap((_) async {
        final session = await repository.fetchSession(sessionId);
        return session.activeParticipants;
      });
    });

final developerSessionProvider =
    FutureProvider.family<DeveloperSession, String>((ref, sessionId) async {
  final repository = ref.watch(collaborationRepositoryProvider);
  if (repository == null) {
    throw StateError('Connect HelloDev to join a coding session.');
  }
  return repository.fetchSession(sessionId);
});
