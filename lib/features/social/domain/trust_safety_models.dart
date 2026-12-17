class SafetyAccount {
  const SafetyAccount({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatarUrl,
  });

  final String id;
  final String username;
  final String displayName;
  final String? avatarUrl;

  factory SafetyAccount.fromMap(Map<String, dynamic> map) {
    return SafetyAccount(
      id: map['id'] as String,
      username: map['username'] as String? ?? 'developer',
      displayName: map['display_name'] as String? ?? 'Developer',
      avatarUrl: map['avatar_url'] as String?,
    );
  }
}

class UserContentReport {
  const UserContentReport({
    required this.id,
    required this.targetType,
    required this.reason,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String targetType;
  final String reason;
  final String status;
  final DateTime createdAt;

  factory UserContentReport.fromMap(Map<String, dynamic> map) {
    return UserContentReport(
      id: map['id'] as String,
      targetType: map['target_type'] as String? ?? 'content',
      reason: map['reason'] as String? ?? 'other',
      status: map['status'] as String? ?? 'open',
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
    );
  }
}

class ActiveAccountRestriction {
  const ActiveAccountRestriction({
    required this.scope,
    required this.reasonCode,
    required this.startsAt,
    this.endsAt,
  });

  final String scope;
  final String reasonCode;
  final DateTime startsAt;
  final DateTime? endsAt;

  factory ActiveAccountRestriction.fromMap(Map<String, dynamic> map) {
    return ActiveAccountRestriction(
      scope: map['scope'] as String? ?? 'account',
      reasonCode: map['reason_code'] as String? ?? 'policy',
      startsAt:
          DateTime.tryParse(map['starts_at'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      endsAt: DateTime.tryParse(map['ends_at'] as String? ?? '')?.toLocal(),
    );
  }
}

class ModerationQueueReport {
  const ModerationQueueReport({
    required this.id,
    required this.targetType,
    required this.targetId,
    required this.reason,
    required this.details,
    required this.status,
    required this.priority,
    required this.reportCount,
    required this.createdAt,
    required this.preview,
    this.targetAuthorId,
  });

  final String id;
  final String targetType;
  final String targetId;
  final String reason;
  final String details;
  final String status;
  final int priority;
  final int reportCount;
  final DateTime createdAt;
  final String preview;
  final String? targetAuthorId;

  factory ModerationQueueReport.fromMap(Map<String, dynamic> map) {
    return ModerationQueueReport(
      id: map['report_id'] as String,
      targetType: map['target_type'] as String? ?? 'content',
      targetId: map['target_id'] as String,
      reason: map['reason'] as String? ?? 'other',
      details: map['details'] as String? ?? '',
      status: map['status'] as String? ?? 'open',
      priority: (map['priority'] as num?)?.toInt() ?? 1,
      reportCount: (map['report_count'] as num?)?.toInt() ?? 1,
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      preview: map['target_preview'] as String? ?? '',
      targetAuthorId: map['target_author_id'] as String?,
    );
  }
}

class ModerationAppeal {
  const ModerationAppeal({
    required this.id,
    required this.userId,
    required this.restrictionId,
    required this.reason,
    required this.status,
    required this.createdAt,
    required this.restrictionScope,
    this.restrictionEndsAt,
  });

  final String id;
  final String userId;
  final String restrictionId;
  final String reason;
  final String status;
  final DateTime createdAt;
  final String restrictionScope;
  final DateTime? restrictionEndsAt;

  factory ModerationAppeal.fromMap(Map<String, dynamic> map) {
    return ModerationAppeal(
      id: map['appeal_id'] as String,
      userId: map['user_id'] as String,
      restrictionId: map['restriction_id'] as String,
      reason: map['reason'] as String? ?? '',
      status: map['status'] as String? ?? 'open',
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      restrictionScope: map['restriction_scope'] as String? ?? 'account',
      restrictionEndsAt: DateTime.tryParse(
        map['restriction_ends_at'] as String? ?? '',
      )?.toLocal(),
    );
  }
}
