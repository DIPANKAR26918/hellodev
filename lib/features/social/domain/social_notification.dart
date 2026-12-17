class SocialNotification {
  const SocialNotification({
    required this.id,
    required this.actorId,
    required this.actorName,
    required this.actorUsername,
    required this.actorAvatarUrl,
    required this.eventType,
    required this.entityType,
    required this.entityId,
    required this.isRead,
    required this.createdAt,
  });

  final String id;
  final String? actorId;
  final String actorName;
  final String actorUsername;
  final String? actorAvatarUrl;
  final String eventType;
  final String entityType;
  final String? entityId;
  final bool isRead;
  final DateTime createdAt;

  String get description {
    return switch (eventType) {
      'follow' => 'started following you',
      'follow_request' => 'requested to follow you',
      'like' => 'liked your developer update',
      'comment' => 'commented on your update',
      'repost' => 'reposted your update',
      'message' => 'sent you a message',
      _ => 'interacted with you',
    };
  }

  factory SocialNotification.fromMap(Map<String, dynamic> map) {
    final rawActor = map['actor'];
    final actor = rawActor is Map
        ? Map<String, dynamic>.from(rawActor)
        : const <String, dynamic>{};

    return SocialNotification(
      id: map['id'] as String,
      actorId: map['actor_id'] as String?,
      actorName: actor['display_name'] as String? ?? 'A developer',
      actorUsername: actor['username'] as String? ?? 'developer',
      actorAvatarUrl: actor['avatar_url'] as String?,
      eventType: map['event_type'] as String? ?? '',
      entityType: map['entity_type'] as String? ?? '',
      entityId: map['entity_id'] as String?,
      isRead: map['is_read'] as bool? ?? false,
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
    );
  }
}
