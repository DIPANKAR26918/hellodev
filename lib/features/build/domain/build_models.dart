Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

List<String> _strings(Object? value) => value is List
    ? value.map((item) => item.toString()).where((item) => item.isNotEmpty).toList()
    : const <String>[];

DateTime _date(Object? value) =>
    DateTime.tryParse(value?.toString() ?? '')?.toLocal() ??
    DateTime.fromMillisecondsSinceEpoch(0);

class BuilderProject {
  const BuilderProject({
    required this.id,
    required this.ownerId,
    required this.title,
    required this.summary,
    required this.description,
    required this.status,
    required this.visibility,
    required this.techStack,
    required this.seekingRoles,
    required this.ownerUsername,
    required this.ownerName,
    required this.ownerAvatarUrl,
    required this.repositoryUrl,
    required this.demoUrl,
    required this.createdAt,
  });

  final String id;
  final String ownerId;
  final String title;
  final String summary;
  final String description;
  final String status;
  final String visibility;
  final List<String> techStack;
  final List<String> seekingRoles;
  final String ownerUsername;
  final String ownerName;
  final String? ownerAvatarUrl;
  final String? repositoryUrl;
  final String? demoUrl;
  final DateTime createdAt;

  factory BuilderProject.fromMap(Map<String, dynamic> row) {
    final owner = _map(row['owner']);
    return BuilderProject(
      id: row['id'] as String,
      ownerId: row['owner_id'] as String,
      title: row['title'] as String? ?? 'Untitled build',
      summary: row['summary'] as String? ?? '',
      description: row['description'] as String? ?? '',
      status: row['status'] as String? ?? 'in_progress',
      visibility: row['visibility'] as String? ?? 'public',
      techStack: _strings(row['tech_stack']),
      seekingRoles: _strings(row['seeking_roles']),
      ownerUsername: owner['username'] as String? ?? 'developer',
      ownerName: owner['display_name'] as String? ?? 'Developer',
      ownerAvatarUrl: owner['avatar_url'] as String?,
      repositoryUrl: row['repository_url'] as String?,
      demoUrl: row['demo_url'] as String?,
      createdAt: _date(row['created_at']),
    );
  }
}

class ProjectMember {
  const ProjectMember({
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

  factory ProjectMember.fromMap(Map<String, dynamic> row) {
    final profile = _map(row['profile']);
    return ProjectMember(
      userId: row['user_id'] as String,
      username: profile['username'] as String? ?? 'developer',
      displayName: profile['display_name'] as String? ?? 'Developer',
      avatarUrl: profile['avatar_url'] as String?,
      role: row['role'] as String? ?? 'contributor',
    );
  }
}

class ProjectTask {
  const ProjectTask({
    required this.id,
    required this.projectId,
    required this.createdBy,
    required this.assigneeId,
    required this.title,
    required this.description,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String projectId;
  final String createdBy;
  final String? assigneeId;
  final String title;
  final String description;
  final String status;
  final DateTime createdAt;

  factory ProjectTask.fromMap(Map<String, dynamic> row) => ProjectTask(
    id: row['id'] as String,
    projectId: row['project_id'] as String,
    createdBy: row['created_by'] as String,
    assigneeId: row['assignee_id'] as String?,
    title: row['title'] as String? ?? '',
    description: row['description'] as String? ?? '',
    status: row['status'] as String? ?? 'todo',
    createdAt: _date(row['created_at']),
  );
}

class ProjectJoinRequest {
  const ProjectJoinRequest({
    required this.id,
    required this.requesterId,
    required this.username,
    required this.displayName,
    required this.avatarUrl,
    required this.requestedRole,
    required this.message,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String requesterId;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final String requestedRole;
  final String message;
  final String status;
  final DateTime createdAt;

  factory ProjectJoinRequest.fromMap(Map<String, dynamic> row) {
    final requester = _map(row['requester']);
    return ProjectJoinRequest(
      id: row['id'] as String,
      requesterId: row['requester_id'] as String,
      username: requester['username'] as String? ?? 'developer',
      displayName: requester['display_name'] as String? ?? 'Developer',
      avatarUrl: requester['avatar_url'] as String?,
      requestedRole: row['requested_role'] as String? ?? 'Contributor',
      message: row['message'] as String? ?? '',
      status: row['status'] as String? ?? 'pending',
      createdAt: _date(row['created_at']),
    );
  }
}

class BuilderProjectDetail {
  const BuilderProjectDetail({
    required this.project,
    required this.members,
    required this.tasks,
    required this.pendingRequests,
    required this.updates,
    required this.discussion,
    required this.resources,
    required this.myRequestStatus,
  });

  final BuilderProject project;
  final List<ProjectMember> members;
  final List<ProjectTask> tasks;
  final List<ProjectJoinRequest> pendingRequests;
  final List<ProjectUpdate> updates;
  final List<ProjectDiscussionPost> discussion;
  final List<ProjectResource> resources;
  final String? myRequestStatus;

  bool isMember(String? userId) =>
      userId != null && members.any((member) => member.userId == userId);
}

class ProjectUpdate {
  const ProjectUpdate({
    required this.id,
    required this.projectId,
    required this.authorId,
    required this.authorUsername,
    required this.authorName,
    required this.authorAvatarUrl,
    required this.updateType,
    required this.title,
    required this.body,
    required this.repositoryUrl,
    required this.demoUrl,
    required this.createdAt,
  });

  final String id;
  final String projectId;
  final String authorId;
  final String authorUsername;
  final String authorName;
  final String? authorAvatarUrl;
  final String updateType;
  final String title;
  final String body;
  final String? repositoryUrl;
  final String? demoUrl;
  final DateTime createdAt;

  factory ProjectUpdate.fromMap(Map<String, dynamic> row) {
    final author = _map(row['author']);
    return ProjectUpdate(
      id: row['id'] as String,
      projectId: row['project_id'] as String,
      authorId: row['author_id'] as String,
      authorUsername: author['username'] as String? ?? 'developer',
      authorName: author['display_name'] as String? ?? 'Developer',
      authorAvatarUrl: author['avatar_url'] as String?,
      updateType: row['update_type'] as String? ?? 'progress',
      title: row['title'] as String? ?? '',
      body: row['body'] as String? ?? '',
      repositoryUrl: row['repository_url'] as String?,
      demoUrl: row['demo_url'] as String?,
      createdAt: _date(row['created_at']),
    );
  }
}

class ProjectDiscussionPost {
  const ProjectDiscussionPost({
    required this.id,
    required this.projectId,
    required this.authorId,
    required this.authorUsername,
    required this.authorName,
    required this.authorAvatarUrl,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String projectId;
  final String authorId;
  final String authorUsername;
  final String authorName;
  final String? authorAvatarUrl;
  final String body;
  final DateTime createdAt;

  factory ProjectDiscussionPost.fromMap(Map<String, dynamic> row) {
    final author = _map(row['author']);
    return ProjectDiscussionPost(
      id: row['id'] as String,
      projectId: row['project_id'] as String,
      authorId: row['author_id'] as String,
      authorUsername: author['username'] as String? ?? 'developer',
      authorName: author['display_name'] as String? ?? 'Developer',
      authorAvatarUrl: author['avatar_url'] as String?,
      body: row['body'] as String? ?? '',
      createdAt: _date(row['created_at']),
    );
  }
}

class ProjectResource {
  const ProjectResource({
    required this.id,
    required this.projectId,
    required this.addedBy,
    required this.resourceType,
    required this.title,
    required this.url,
    required this.createdAt,
  });

  final String id;
  final String projectId;
  final String addedBy;
  final String resourceType;
  final String title;
  final String url;
  final DateTime createdAt;

  factory ProjectResource.fromMap(Map<String, dynamic> row) => ProjectResource(
    id: row['id'] as String,
    projectId: row['project_id'] as String,
    addedBy: row['added_by'] as String,
    resourceType: row['resource_type'] as String? ?? 'other',
    title: row['title'] as String? ?? '',
    url: row['url'] as String? ?? '',
    createdAt: _date(row['created_at']),
  );
}

class HelpRequest {
  const HelpRequest({
    required this.id,
    required this.authorId,
    required this.authorUsername,
    required this.authorName,
    required this.authorAvatarUrl,
    required this.requestType,
    required this.title,
    required this.description,
    required this.techStack,
    required this.codeSnippet,
    required this.repositoryUrl,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String authorId;
  final String authorUsername;
  final String authorName;
  final String? authorAvatarUrl;
  final String requestType;
  final String title;
  final String description;
  final List<String> techStack;
  final String codeSnippet;
  final String? repositoryUrl;
  final String status;
  final DateTime createdAt;

  factory HelpRequest.fromMap(Map<String, dynamic> row) {
    final author = _map(row['author']);
    return HelpRequest(
      id: row['id'] as String,
      authorId: row['author_id'] as String,
      authorUsername: author['username'] as String? ?? 'developer',
      authorName: author['display_name'] as String? ?? 'Developer',
      authorAvatarUrl: author['avatar_url'] as String?,
      requestType: row['request_type'] as String? ?? 'question',
      title: row['title'] as String? ?? '',
      description: row['description'] as String? ?? '',
      techStack: _strings(row['tech_stack']),
      codeSnippet: row['code_snippet'] as String? ?? '',
      repositoryUrl: row['repository_url'] as String?,
      status: row['status'] as String? ?? 'open',
      createdAt: _date(row['created_at']),
    );
  }
}

class HelpResponse {
  const HelpResponse({
    required this.id,
    required this.requestId,
    required this.authorId,
    required this.authorUsername,
    required this.authorName,
    required this.authorAvatarUrl,
    required this.body,
    required this.codeSnippet,
    required this.repositoryUrl,
    required this.isAccepted,
    required this.createdAt,
  });

  final String id;
  final String requestId;
  final String authorId;
  final String authorUsername;
  final String authorName;
  final String? authorAvatarUrl;
  final String body;
  final String codeSnippet;
  final String? repositoryUrl;
  final bool isAccepted;
  final DateTime createdAt;

  factory HelpResponse.fromMap(Map<String, dynamic> row) {
    final author = _map(row['author']);
    return HelpResponse(
      id: row['id'] as String,
      requestId: row['request_id'] as String,
      authorId: row['author_id'] as String,
      authorUsername: author['username'] as String? ?? 'developer',
      authorName: author['display_name'] as String? ?? 'Developer',
      authorAvatarUrl: author['avatar_url'] as String?,
      body: row['body'] as String? ?? '',
      codeSnippet: row['code_snippet'] as String? ?? '',
      repositoryUrl: row['repository_url'] as String?,
      isAccepted: row['is_accepted'] as bool? ?? false,
      createdAt: _date(row['created_at']),
    );
  }
}

class HelpRequestDetail {
  const HelpRequestDetail({
    required this.request,
    required this.responses,
  });

  final HelpRequest request;
  final List<HelpResponse> responses;
}

class DevMission {
  const DevMission({
    required this.id,
    required this.slug,
    required this.title,
    required this.summary,
    required this.brief,
    required this.difficulty,
    required this.techStack,
    required this.requirements,
    required this.deadlineAt,
  });

  final String id;
  final String slug;
  final String title;
  final String summary;
  final String brief;
  final String difficulty;
  final List<String> techStack;
  final List<String> requirements;
  final DateTime? deadlineAt;

  factory DevMission.fromMap(Map<String, dynamic> row) => DevMission(
    id: row['id'] as String,
    slug: row['slug'] as String? ?? '',
    title: row['title'] as String? ?? '',
    summary: row['summary'] as String? ?? '',
    brief: row['brief'] as String? ?? '',
    difficulty: row['difficulty'] as String? ?? 'intermediate',
    techStack: _strings(row['tech_stack']),
    requirements: _strings(row['requirements']),
    deadlineAt: DateTime.tryParse(row['deadline_at']?.toString() ?? '')?.toLocal(),
  );
}

class MissionSubmission {
  const MissionSubmission({
    required this.id,
    required this.missionId,
    required this.userId,
    required this.username,
    required this.displayName,
    required this.avatarUrl,
    required this.description,
    required this.repositoryUrl,
    required this.demoUrl,
    required this.reviewStatus,
    required this.submittedAt,
  });

  final String id;
  final String missionId;
  final String userId;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final String description;
  final String? repositoryUrl;
  final String? demoUrl;
  final String reviewStatus;
  final DateTime submittedAt;

  factory MissionSubmission.fromMap(Map<String, dynamic> row) {
    final author = _map(row['author']);
    return MissionSubmission(
        id: row['id'] as String,
        missionId: row['mission_id'] as String,
        userId: row['user_id'] as String,
        username: author['username'] as String? ?? 'developer',
        displayName: author['display_name'] as String? ?? 'Developer',
        avatarUrl: author['avatar_url'] as String?,
        description: row['description'] as String? ?? '',
        repositoryUrl: row['repository_url'] as String?,
        demoUrl: row['demo_url'] as String?,
        reviewStatus: row['review_status'] as String? ?? 'submitted',
        submittedAt: _date(row['submitted_at']),
      );
  }
}

class BuilderReputation {
  const BuilderReputation({
    required this.points,
    required this.acceptedSolutions,
    required this.projectsJoined,
    required this.missionsSubmitted,
  });

  final int points;
  final int acceptedSolutions;
  final int projectsJoined;
  final int missionsSubmitted;

  const BuilderReputation.empty()
      : points = 0,
        acceptedSolutions = 0,
        projectsJoined = 0,
        missionsSubmitted = 0;

  factory BuilderReputation.fromMap(Map<String, dynamic> row) =>
      BuilderReputation(
        points: (row['points'] as num?)?.toInt() ?? 0,
        acceptedSolutions: (row['accepted_solutions'] as num?)?.toInt() ?? 0,
        projectsJoined: (row['projects_joined'] as num?)?.toInt() ?? 0,
        missionsSubmitted: (row['missions_submitted'] as num?)?.toInt() ?? 0,
      );
}

class CommunityBuildUpdate {
  const CommunityBuildUpdate({
    required this.id,
    required this.projectId,
    required this.projectTitle,
    required this.authorId,
    required this.authorUsername,
    required this.authorName,
    required this.authorAvatarUrl,
    required this.updateType,
    required this.title,
    required this.body,
    required this.repositoryUrl,
    required this.demoUrl,
    required this.createdAt,
  });

  final String id;
  final String projectId;
  final String projectTitle;
  final String authorId;
  final String authorUsername;
  final String authorName;
  final String? authorAvatarUrl;
  final String updateType;
  final String title;
  final String body;
  final String? repositoryUrl;
  final String? demoUrl;
  final DateTime createdAt;

  factory CommunityBuildUpdate.fromMap(Map<String, dynamic> row) {
    final author = _map(row['author']);
    final project = _map(row['project']);
    return CommunityBuildUpdate(
      id: row['id'] as String,
      projectId: row['project_id'] as String,
      projectTitle: project['title'] as String? ?? 'Untitled project',
      authorId: row['author_id'] as String,
      authorUsername: author['username'] as String? ?? 'developer',
      authorName: author['display_name'] as String? ?? 'Developer',
      authorAvatarUrl: author['avatar_url'] as String?,
      updateType: row['update_type'] as String? ?? 'progress',
      title: row['title'] as String? ?? '',
      body: row['body'] as String? ?? '',
      repositoryUrl: row['repository_url'] as String?,
      demoUrl: row['demo_url'] as String?,
      createdAt: _date(row['created_at']),
    );
  }
}

class BuilderContributor {
  const BuilderContributor({
    required this.userId,
    required this.username,
    required this.displayName,
    required this.avatarUrl,
    required this.points,
    required this.acceptedSolutions,
    required this.projectsJoined,
    required this.missionsSubmitted,
  });

  final String userId;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final int points;
  final int acceptedSolutions;
  final int projectsJoined;
  final int missionsSubmitted;

  factory BuilderContributor.fromMap(Map<String, dynamic> row) =>
      BuilderContributor(
        userId: row['user_id'] as String,
        username: row['username'] as String? ?? 'developer',
        displayName: row['display_name'] as String? ?? 'Developer',
        avatarUrl: row['avatar_url'] as String?,
        points: (row['points'] as num?)?.toInt() ?? 0,
        acceptedSolutions: (row['accepted_solutions'] as num?)?.toInt() ?? 0,
        projectsJoined: (row['projects_joined'] as num?)?.toInt() ?? 0,
        missionsSubmitted: (row['missions_submitted'] as num?)?.toInt() ?? 0,
      );
}
