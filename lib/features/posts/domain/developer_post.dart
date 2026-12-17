enum DeveloperPostType {
  buildLog('build_log', 'Build log'),
  projectShowcase('project_showcase', 'Project showcase'),
  technicalDiscussion('technical_discussion', 'Technical discussion'),
  collaborationRequest('collaboration_request', 'Collaboration request');

  const DeveloperPostType(this.value, this.label);

  final String value;
  final String label;

  static DeveloperPostType fromValue(String value) {
    return DeveloperPostType.values.firstWhere(
      (type) => type.value == value,
      orElse: () => DeveloperPostType.technicalDiscussion,
    );
  }
}

class DeveloperPost {
  const DeveloperPost({
    required this.id,
    required this.authorId,
    required this.authorUsername,
    required this.authorDisplayName,
    required this.authorAvatarUrl,
    required this.type,
    required this.title,
    required this.body,
    required this.repositoryUrl,
    required this.projectUrl,
    required this.techStack,
    required this.createdAt,
  });

  final String id;
  final String authorId;
  final String authorUsername;
  final String authorDisplayName;
  final String? authorAvatarUrl;
  final DeveloperPostType type;
  final String? title;
  final String body;
  final String? repositoryUrl;
  final String? projectUrl;
  final List<String> techStack;
  final DateTime createdAt;

  factory DeveloperPost.fromMap(Map<String, dynamic> map) {
    final authorValue = map['author'];
    final author = authorValue is Map
        ? Map<String, dynamic>.from(authorValue)
        : const <String, dynamic>{};
    final stackValue = map['tech_stack'];

    return DeveloperPost(
      id: map['id'] as String,
      authorId: map['author_id'] as String,
      authorUsername: (author['username'] as String?) ?? 'developer',
      authorDisplayName: (author['display_name'] as String?) ?? 'Developer',
      authorAvatarUrl: author['avatar_url'] as String?,
      type: DeveloperPostType.fromValue(map['post_type'] as String? ?? ''),
      title: map['title'] as String?,
      body: map['body'] as String? ?? '',
      repositoryUrl: map['repository_url'] as String?,
      projectUrl: map['project_url'] as String?,
      techStack: (stackValue is List ? stackValue : const <dynamic>[])
          .map((item) => item.toString())
          .toList(growable: false),
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
    );
  }
}
