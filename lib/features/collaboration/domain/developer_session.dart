class DeveloperSession {
  const DeveloperSession({
    required this.id,
    required this.hostId,
    required this.hostUsername,
    required this.hostDisplayName,
    required this.hostAvatarUrl,
    required this.title,
    required this.description,
    required this.sessionKind,
    required this.programmingLanguage,
    required this.status,
    required this.codeContent,
    required this.codeVersion,
    required this.participantCount,
    required this.createdAt,
    this.topic = 'General',
    this.vscodeLiveShareUrl,
    this.broadcastStatus = 'offline',
    this.playbackUrl,
    this.participants = const [],
  });

  final String id;
  final String hostId;
  final String hostUsername;
  final String hostDisplayName;
  final String? hostAvatarUrl;
  final String title;
  final String description;
  final String sessionKind;
  final String programmingLanguage;
  final String status;
  final String codeContent;
  final int codeVersion;
  final int participantCount;
  final DateTime createdAt;
  final String topic;
  final String? vscodeLiveShareUrl;
  final String broadcastStatus;
  final String? playbackUrl;
  final List<DeveloperSessionParticipant> participants;

  DeveloperSession copyWith({
    String? codeContent,
    int? codeVersion,
    String? status,
    int? participantCount,
    String? vscodeLiveShareUrl,
    bool clearVsCodeLiveShareUrl = false,
    String? broadcastStatus,
    String? playbackUrl,
    bool clearPlaybackUrl = false,
    List<DeveloperSessionParticipant>? participants,
  }) {
    return DeveloperSession(
      id: id,
      hostId: hostId,
      hostUsername: hostUsername,
      hostDisplayName: hostDisplayName,
      hostAvatarUrl: hostAvatarUrl,
      title: title,
      description: description,
      sessionKind: sessionKind,
      programmingLanguage: programmingLanguage,
      status: status ?? this.status,
      codeContent: codeContent ?? this.codeContent,
      codeVersion: codeVersion ?? this.codeVersion,
      participantCount: participantCount ?? this.participantCount,
      createdAt: createdAt,
      topic: topic,
      vscodeLiveShareUrl: clearVsCodeLiveShareUrl
          ? null
          : vscodeLiveShareUrl ?? this.vscodeLiveShareUrl,
      broadcastStatus: broadcastStatus ?? this.broadcastStatus,
      playbackUrl: clearPlaybackUrl ? null : playbackUrl ?? this.playbackUrl,
      participants: participants ?? this.participants,
    );
  }

  bool get isPairProgramming => sessionKind == 'pair_programming';
  bool get isLive => status == 'live';

  List<DeveloperSessionParticipant> get activeParticipants =>
      participants.where((participant) => participant.isCurrentlyActive).toList(
        growable: false,
      );

  int get liveViewerCount => activeParticipants
      .where((participant) => participant.role != 'host')
      .length;

  factory DeveloperSession.fromMap(Map<String, dynamic> row) {
    final hostRaw = row['host'];
    final host = hostRaw is Map
        ? Map<String, dynamic>.from(hostRaw)
        : const <String, dynamic>{};
    final participantsRaw = row['participants'];
    final List<dynamic> participants = participantsRaw is List
        ? participantsRaw
        : const <dynamic>[];

    return DeveloperSession(
      id: row['id'] as String,
      hostId: row['host_id'] as String,
      hostUsername: host['username'] as String? ?? 'developer',
      hostDisplayName: host['display_name'] as String? ?? 'Developer',
      hostAvatarUrl: host['avatar_url'] as String?,
      title: row['title'] as String? ?? '',
      description: row['description'] as String? ?? '',
      sessionKind: row['session_kind'] as String? ?? 'pair_programming',
      programmingLanguage: row['programming_language'] as String? ?? 'text',
      status: row['status'] as String? ?? 'live',
      codeContent: row['code_content'] as String? ?? '',
      codeVersion: (row['code_version'] as num?)?.toInt() ?? 0,
      participantCount: participants.length,
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      topic: row['topic'] as String? ?? 'General',
      vscodeLiveShareUrl: row['vscode_live_share_url'] as String?,
      broadcastStatus: row['broadcast_status'] as String? ?? 'offline',
      playbackUrl: row['playback_url'] as String?,
      participants: participants.map((item) => DeveloperSessionParticipant.fromMap(
        Map<String, dynamic>.from(item as Map),
      )).toList(growable: false),
    );
  }
}


class DeveloperSessionParticipant {
  const DeveloperSessionParticipant({
    required this.userId,
    required this.displayName,
    required this.username,
    required this.avatarUrl,
    required this.role,
    this.lastSeenAt,
  });

  final String userId;
  final String displayName;
  final String username;
  final String? avatarUrl;
  final String role;
  final DateTime? lastSeenAt;

  bool get isCurrentlyActive {
    final seenAt = lastSeenAt;
    if (seenAt == null) return false;
    final age = DateTime.now().toUtc().difference(seenAt.toUtc());
    return age >= const Duration(seconds: -30) &&
        age <= const Duration(seconds: 90);
  }

  factory DeveloperSessionParticipant.fromMap(Map<String, dynamic> row) {
    final rawProfile = row['profile'];
    final profile = rawProfile is Map
        ? Map<String, dynamic>.from(rawProfile)
        : const <String, dynamic>{};
    return DeveloperSessionParticipant(
      userId: row['user_id'] as String? ?? '',
      displayName: profile['display_name'] as String? ?? 'Developer',
      username: profile['username'] as String? ?? 'developer',
      avatarUrl: profile['avatar_url'] as String?,
      role: row['role'] as String? ?? 'participant',
      lastSeenAt: DateTime.tryParse(row['last_seen_at']?.toString() ?? ''),
    );
  }
}

class DeveloperSessionMessage {
  const DeveloperSessionMessage({
    required this.id,
    required this.sessionId,
    required this.senderId,
    required this.senderName,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String sessionId;
  final String senderId;
  final String senderName;
  final String body;
  final DateTime createdAt;

  factory DeveloperSessionMessage.fromMap(Map<String, dynamic> row) {
    final senderRaw = row['sender'];
    final sender = senderRaw is Map
        ? Map<String, dynamic>.from(senderRaw)
        : const <String, dynamic>{};
    return DeveloperSessionMessage(
      id: row['id'] as String,
      sessionId: row['session_id'] as String,
      senderId: row['sender_id'] as String,
      senderName: sender['display_name'] as String? ?? 'Developer',
      body: row['body'] as String? ?? '',
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}


class LiveRoomCredentials {
  const LiveRoomCredentials({
    required this.serverUrl,
    required this.token,
    required this.identity,
    required this.isHost,
  });

  final String serverUrl;
  final String token;
  final String identity;
  final bool isHost;

  factory LiveRoomCredentials.fromMap(Map<String, dynamic> map) {
    final serverUrl = map['serverUrl'] as String? ?? '';
    final token = map['token'] as String? ?? '';
    final identity = map['identity'] as String? ?? '';
    if (serverUrl.isEmpty || token.isEmpty || identity.isEmpty) {
      throw const FormatException('The live room did not return valid connection credentials.');
    }
    return LiveRoomCredentials(
      serverUrl: serverUrl,
      token: token,
      identity: identity,
      isHost: map['isHost'] == true,
    );
  }
}


class LiveBroadcastCredentials {
  const LiveBroadcastCredentials({
    required this.egressId,
    required this.playbackUrl,
    required this.broadcastStatus,
    required this.alreadyRunning,
  });

  final String egressId;
  final String playbackUrl;
  final String broadcastStatus;
  final bool alreadyRunning;

  factory LiveBroadcastCredentials.fromMap(Map<String, dynamic> map) {
    final egressId = map['egressId'] as String? ?? '';
    final playbackUrl = map['playbackUrl'] as String? ?? '';
    final broadcastStatus = map['broadcastStatus'] as String? ?? 'offline';
    if (egressId.isEmpty || playbackUrl.isEmpty) {
      throw const FormatException(
        'The live broadcast did not return valid playback credentials.',
      );
    }
    return LiveBroadcastCredentials(
      egressId: egressId,
      playbackUrl: playbackUrl,
      broadcastStatus: broadcastStatus,
      alreadyRunning: map['alreadyRunning'] == true,
    );
  }
}
