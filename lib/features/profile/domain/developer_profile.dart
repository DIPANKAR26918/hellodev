class DeveloperProfile {
  const DeveloperProfile({
    required this.id,
    required this.username,
    required this.displayName,
    required this.bio,
    required this.techStack,
    required this.onboardingCompleted,
    this.avatarUrl,
    this.githubUrl,
    this.websiteUrl,
  });

  final String id;
  final String username;
  final String displayName;
  final String bio;
  final String? avatarUrl;
  final String? githubUrl;
  final String? websiteUrl;
  final List<String> techStack;
  final bool onboardingCompleted;

  factory DeveloperProfile.fromMap(Map<String, dynamic> map) {
    final rawStack = map['tech_stack'] as List<dynamic>? ?? const [];

    return DeveloperProfile(
      id: map['id'] as String,
      username: map['username'] as String,
      displayName: map['display_name'] as String,
      bio: map['bio'] as String? ?? '',
      avatarUrl: map['avatar_url'] as String?,
      githubUrl: map['github_url'] as String?,
      websiteUrl: map['website_url'] as String?,
      techStack: rawStack
          .map((item) => item.toString())
          .toList(growable: false),
      onboardingCompleted: map['onboarding_completed'] as bool? ?? false,
    );
  }
}
