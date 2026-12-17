import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/social_notification.dart';

class NotificationRepository {
  NotificationRepository(this._client);

  final SupabaseClient _client;

  Future<List<SocialNotification>> fetchNotifications() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];

    final rows = await _client
        .from('notifications')
        .select(
          'id, actor_id, event_type, entity_type, entity_id, is_read, created_at, '
          'actor:profiles!notifications_actor_id_fkey('
          'username, display_name, avatar_url)',
        )
        .eq('recipient_id', userId)
        .order('created_at', ascending: false)
        .limit(75);

    return rows
        .map((row) => SocialNotification.fromMap(
              Map<String, dynamic>.from(row),
            ))
        .toList(growable: false);
  }

  Future<void> markRead(String notificationId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;

    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('id', notificationId)
        .eq('recipient_id', userId);
  }

  Future<void> markAllRead() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;

    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('recipient_id', userId)
        .eq('is_read', false);
  }

  Future<void> resolveFollowRequest({
    required String requesterId,
    required bool accept,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;

    if (accept) {
      await _client
          .from('follows')
          .update({
            'status': 'accepted',
            'accepted_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('follower_id', requesterId)
          .eq('following_id', userId)
          .eq('status', 'pending');
    } else {
      await _client
          .from('follows')
          .delete()
          .eq('follower_id', requesterId)
          .eq('following_id', userId)
          .eq('status', 'pending');
    }
  }
}
