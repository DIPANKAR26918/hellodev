import 'dart:typed_data';

class ChatParticipant {
  const ChatParticipant({
    required this.userId,
    required this.username,
    required this.displayName,
    required this.avatarUrl,
    required this.role,
  });

  final String userId;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final String role;

  factory ChatParticipant.fromMap(Map<String, dynamic> map) {
    final rawProfile = map['profile'];
    final profile = rawProfile is Map
        ? Map<String, dynamic>.from(rawProfile)
        : const <String, dynamic>{};

    return ChatParticipant(
      userId: map['user_id'] as String,
      username: profile['username'] as String? ?? 'developer',
      displayName: profile['display_name'] as String? ?? 'Developer',
      avatarUrl: profile['avatar_url'] as String?,
      role: map['member_role'] as String? ?? 'member',
    );
  }
}

class ChatConversation {
  const ChatConversation({
    required this.id,
    required this.type,
    required this.title,
    required this.createdBy,
    required this.members,
    required this.lastMessagePreview,
    required this.lastMessageAt,
    required this.hasUnread,
    this.currentUserRole = 'member',
    this.isMuted = false,
  });

  final String id;
  final String type;
  final String title;
  final String createdBy;
  final List<ChatParticipant> members;
  final String lastMessagePreview;
  final DateTime? lastMessageAt;
  final bool hasUnread;
  final String currentUserRole;
  final bool isMuted;

  bool get isGroup => type == 'group';
  bool get canManageMembers => currentUserRole == 'admin';
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.senderUsername,
    required this.senderDisplayName,
    required this.senderAvatarUrl,
    required this.body,
    required this.messageType,
    required this.createdAt,
    required this.isDeleted,
    this.isEncrypted = false,
    this.mediaPath,
    this.mediaUrl,
    this.mediaBytes,
    this.mediaLocalPath,
    this.reactionCounts = const <String, int>{},
    this.myReaction,
    this.deliveredCount = 0,
    this.readCount = 0,
    this.recipientCount = 0,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String senderUsername;
  final String senderDisplayName;
  final String? senderAvatarUrl;
  final String body;
  final String messageType;
  final DateTime createdAt;
  final bool isDeleted;
  final bool isEncrypted;
  final String? mediaPath;
  final String? mediaUrl;
  final Uint8List? mediaBytes;
  final String? mediaLocalPath;
  final Map<String, int> reactionCounts;
  final String? myReaction;
  final int deliveredCount;
  final int readCount;
  final int recipientCount;

  factory ChatMessage.fromMap(
    Map<String, dynamic> map, {
    String? mediaUrl,
    Uint8List? mediaBytes,
    String? mediaLocalPath,
    Map<String, int> reactionCounts = const <String, int>{},
    String? myReaction,
    int deliveredCount = 0,
    int readCount = 0,
    int recipientCount = 0,
  }) {
    final rawSender = map['sender'];
    final sender = rawSender is Map
        ? Map<String, dynamic>.from(rawSender)
        : const <String, dynamic>{};

    return ChatMessage(
      id: map['id'] as String,
      conversationId: map['conversation_id'] as String,
      senderId: map['sender_id'] as String,
      senderUsername: sender['username'] as String? ?? 'developer',
      senderDisplayName: sender['display_name'] as String? ?? 'Developer',
      senderAvatarUrl: sender['avatar_url'] as String?,
      body: map['body'] as String? ?? '',
      messageType: map['message_type'] as String? ?? 'text',
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      isDeleted: map['deleted_at'] != null,
      isEncrypted: map['is_encrypted'] == true,
      mediaPath: map['media_path'] as String?,
      mediaUrl: mediaUrl,
      mediaBytes: mediaBytes,
      mediaLocalPath: mediaLocalPath,
      reactionCounts: reactionCounts,
      myReaction: myReaction,
      deliveredCount: deliveredCount,
      readCount: readCount,
      recipientCount: recipientCount,
    );
  }

  bool get hasMedia =>
      mediaPath != null &&
      (mediaUrl != null || mediaBytes != null || mediaLocalPath != null);
}
