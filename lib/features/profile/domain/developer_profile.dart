class DeveloperProfile {
  const DeveloperProfile({
    required this.id,
    required this.username,
    required this.displayName,
    required this.bio,
    required this.avatarUrl,
    required this.githubUrl,
    required this.websiteUrl,
    required this.techStack,
    required this.isPrivate,
    this.followStatus = 'none',
    this.collaborationRoles = const [],
    this.availabilityStatus = 'open',
    this.isVerified = false,
  });

  final String id;
  final String username;
  final String displayName;
  final String bio;
  final String? avatarUrl;
  final String? githubUrl;
  final String? websiteUrl;
  final List<String> techStack;
  final bool isPrivate;
  final String followStatus;
  final List<String> collaborationRoles;
  final String availabilityStatus;
  final bool isVerified;

  bool get isFollowing => followStatus == 'accepted';
  bool get hasPendingFollowRequest => followStatus == 'pending';

  factory DeveloperProfile.fromMap(Map<String, dynamic> map) {
    return DeveloperProfile(
      id: map['id'] as String,
      username: map['username'] as String,
      displayName: map['display_name'] as String,
      bio: (map['bio'] as String?) ?? '',
      avatarUrl: map['avatar_url'] as String?,
      githubUrl: map['github_url'] as String?,
      websiteUrl: map['website_url'] as String?,
      techStack: (map['tech_stack'] as List<dynamic>? ?? const [])
          .map((item) => item.toString())
          .toList(growable: false),
      isPrivate: map['is_private'] as bool? ?? false,
      followStatus: map['follow_status'] as String? ?? 'none',
      collaborationRoles: (map['collaboration_roles'] as List<dynamic>? ?? const [])
          .map((item) => item.toString())
          .toList(growable: false),
      availabilityStatus: map['availability_status'] as String? ?? 'open',
      isVerified: map['is_verified'] as bool? ?? false,
    );
  }
}

class DeveloperProfileStats {
  const DeveloperProfileStats({
    required this.posts,
    required this.followers,
    required this.following,
  });

  final int posts;
  final int followers;
  final int following;
}
