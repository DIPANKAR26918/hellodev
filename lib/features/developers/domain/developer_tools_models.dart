import 'package:flutter/foundation.dart';

class DeveloperSearchFilters {
  const DeveloperSearchFilters({
    this.query = '',
    this.skills = const [],
    this.roles = const [],
    this.verifiedOnly = false,
    this.availability = 'any',
  });

  final String query;
  final List<String> skills;
  final List<String> roles;
  final bool verifiedOnly;
  final String availability;

  @override
  bool operator ==(Object other) =>
      other is DeveloperSearchFilters &&
      other.query == query &&
      listEquals(other.skills, skills) &&
      listEquals(other.roles, roles) &&
      other.verifiedOnly == verifiedOnly &&
      other.availability == availability;

  @override
  int get hashCode => Object.hash(
    query,
    Object.hashAll(skills),
    Object.hashAll(roles),
    verifiedOnly,
    availability,
  );
}

class DeveloperDirectoryEntry {
  const DeveloperDirectoryEntry({
    required this.id,
    required this.username,
    required this.displayName,
    required this.bio,
    required this.avatarUrl,
    required this.techStack,
    required this.collaborationRoles,
    required this.availabilityStatus,
    required this.isVerified,
    this.matchScore = 0,
    this.matchedSkills = const [],
    this.matchedRoles = const [],
    this.distanceKm,
  });

  final String id;
  final String username;
  final String displayName;
  final String bio;
  final String? avatarUrl;
  final List<String> techStack;
  final List<String> collaborationRoles;
  final String availabilityStatus;
  final bool isVerified;
  final int matchScore;
  final List<String> matchedSkills;
  final List<String> matchedRoles;
  final int? distanceKm;

  factory DeveloperDirectoryEntry.fromMap(Map<String, dynamic> row) {
    List<String> strings(String key) =>
        (row[key] as List<dynamic>? ?? const [])
            .map((value) => value.toString())
            .toList(growable: false);

    return DeveloperDirectoryEntry(
      id: row['id'] as String? ?? row['user_id'] as String,
      username: row['username'] as String? ?? 'developer',
      displayName: row['display_name'] as String? ?? 'Developer',
      bio: row['bio'] as String? ?? '',
      avatarUrl: row['avatar_url'] as String?,
      techStack: strings('tech_stack'),
      collaborationRoles: strings('collaboration_roles'),
      availabilityStatus: row['availability_status'] as String? ?? 'open',
      isVerified: row['is_verified'] as bool? ?? false,
      matchScore: (row['match_score'] as num?)?.toInt() ?? 0,
      matchedSkills: strings('matched_skills'),
      matchedRoles: strings('matched_roles'),
      distanceKm: (row['distance_km'] as num?)?.round(),
    );
  }
}

class DeveloperPortfolioItem {
  const DeveloperPortfolioItem({
    required this.id,
    required this.userId,
    required this.title,
    required this.summary,
    required this.category,
    required this.repositoryUrl,
    required this.demoUrl,
    required this.techStack,
    required this.isFeatured,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final String title;
  final String summary;
  final String category;
  final String? repositoryUrl;
  final String? demoUrl;
  final List<String> techStack;
  final bool isFeatured;
  final DateTime createdAt;

  factory DeveloperPortfolioItem.fromMap(Map<String, dynamic> row) {
    return DeveloperPortfolioItem(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      title: row['title'] as String? ?? '',
      summary: row['summary'] as String? ?? '',
      category: row['category'] as String? ?? 'project',
      repositoryUrl: row['repository_url'] as String?,
      demoUrl: row['demo_url'] as String?,
      techStack: (row['tech_stack'] as List<dynamic>? ?? const [])
          .map((item) => item.toString())
          .toList(growable: false),
      isFeatured: row['is_featured'] as bool? ?? false,
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

class DeveloperVerificationRequest {
  const DeveloperVerificationRequest({
    required this.id,
    required this.status,
    required this.evidenceUrl,
    required this.notes,
    required this.createdAt,
  });

  final String id;
  final String status;
  final String evidenceUrl;
  final String notes;
  final DateTime createdAt;

  factory DeveloperVerificationRequest.fromMap(Map<String, dynamic> row) =>
      DeveloperVerificationRequest(
        id: row['id'] as String,
        status: row['status'] as String? ?? 'pending',
        evidenceUrl: row['evidence_url'] as String? ?? '',
        notes: row['notes'] as String? ?? '',
        createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}
