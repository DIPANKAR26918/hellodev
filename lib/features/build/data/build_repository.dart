import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/build_models.dart';

class BuildRepository {
  BuildRepository(this._client);

  final SupabaseClient _client;

  String? get currentUserId => _client.auth.currentUser?.id;

  static const _projectSelect =
      '*,owner:profiles!builder_projects_owner_id_fkey(username,display_name,avatar_url)';
  static const _helpSelect =
      '*,author:profiles!help_requests_author_id_fkey(username,display_name,avatar_url)';

  Future<List<BuilderProject>> fetchProjects() async {
    final rows = await _client
        .from('builder_projects')
        .select(_projectSelect)
        .order('created_at', ascending: false)
        .limit(40);
    return rows.map(BuilderProject.fromMap).toList(growable: false);
  }

  Future<BuilderProjectDetail> fetchProjectDetail(String projectId) async {
    final row = await _client
        .from('builder_projects')
        .select(_projectSelect)
        .eq('id', projectId)
        .maybeSingle();
    if (row == null) throw StateError('This project is no longer available.');

    final userId = currentUserId;
    final values = await Future.wait<Object?>([
      _client.from('project_members').select(
        'project_id,user_id,role,joined_at,profile:profiles!project_members_user_id_fkey(username,display_name,avatar_url)',
      ).eq('project_id', projectId).order('joined_at'),
      _client.from('project_tasks').select().eq('project_id', projectId).order('created_at'),
      _client.from('project_join_requests').select(
        'id,project_id,requester_id,requested_role,message,status,created_at,requester:profiles!project_join_requests_requester_id_fkey(username,display_name,avatar_url)',
      ).eq('project_id', projectId).eq('status', 'pending').order('created_at', ascending: false),
      userId == null
          ? Future<Map<String, dynamic>?>.value(null)
          : _client.from('project_join_requests').select('status')
              .eq('project_id', projectId).eq('requester_id', userId).maybeSingle(),
    ]);

    return BuilderProjectDetail(
      project: BuilderProject.fromMap(row),
      members: (values[0] as List).map((item) =>
        ProjectMember.fromMap(Map<String, dynamic>.from(item))).toList(growable: false),
      tasks: (values[1] as List).map((item) =>
        ProjectTask.fromMap(Map<String, dynamic>.from(item))).toList(growable: false),
      pendingRequests: (values[2] as List).map((item) =>
        ProjectJoinRequest.fromMap(Map<String, dynamic>.from(item))).toList(growable: false),
      myRequestStatus: (values[3] as Map<String, dynamic>?)?['status'] as String?,
    );
  }

  Future<String> createProject({
    required String title,
    required String summary,
    required String description,
    required List<String> techStack,
    required List<String> seekingRoles,
    required String status,
    required String visibility,
    String? repositoryUrl,
    String? demoUrl,
  }) async {
    final userId = currentUserId;
    if (userId == null) throw const AuthException('Sign in to create a project.');
    final row = await _client.from('builder_projects').insert({
      'owner_id': userId,
      'title': title.trim(),
      'summary': summary.trim(),
      'description': description.trim(),
      'tech_stack': techStack,
      'seeking_roles': seekingRoles,
      'status': status,
      'visibility': visibility,
      'repository_url': _nullableUrl(repositoryUrl),
      'demo_url': _nullableUrl(demoUrl),
    }).select('id').single();
    return row['id'] as String;
  }

  Future<void> requestToJoinProject({
    required String projectId,
    required String requestedRole,
    required String message,
  }) async {
    if (currentUserId == null) throw const AuthException('Sign in to request access.');
    await _client.rpc('request_to_join_builder_project', params: {
      'p_project_id': projectId,
      'p_requested_role': requestedRole.trim(),
      'p_message': message.trim(),
    });
  }

  Future<void> respondToJoinRequest({
    required String requestId,
    required bool accept,
  }) async {
    await _client.rpc('respond_to_builder_join_request', params: {
      'p_request_id': requestId,
      'p_accept': accept,
    });
  }

  Future<String> addProjectTask({
    required String projectId,
    required String title,
    required String description,
  }) async {
    final userId = currentUserId;
    if (userId == null) throw const AuthException('Sign in to add a task.');
    final row = await _client.from('project_tasks').insert({
      'project_id': projectId,
      'created_by': userId,
      'title': title.trim(),
      'description': description.trim(),
    }).select('id').single();
    return row['id'] as String;
  }

  Future<void> updateTaskStatus({
    required String taskId,
    required String status,
  }) async {
    await _client.from('project_tasks').update({'status': status}).eq('id', taskId);
  }

  Future<List<HelpRequest>> fetchHelpRequests() async {
    final rows = await _client.from('help_requests').select(_helpSelect)
        .inFilter('status', ['open', 'in_progress'])
        .order('created_at', ascending: false).limit(40);
    return rows.map(HelpRequest.fromMap).toList(growable: false);
  }

  Future<String> createHelpRequest({
    required String requestType,
    required String title,
    required String description,
    required List<String> techStack,
    required String codeSnippet,
    String? repositoryUrl,
  }) async {
    final userId = currentUserId;
    if (userId == null) throw const AuthException('Sign in to ask for help.');
    final row = await _client.from('help_requests').insert({
      'author_id': userId,
      'request_type': requestType,
      'title': title.trim(),
      'description': description.trim(),
      'tech_stack': techStack,
      'code_snippet': codeSnippet.trim(),
      'repository_url': _nullableUrl(repositoryUrl),
    }).select('id').single();
    return row['id'] as String;
  }

  Future<HelpRequestDetail> fetchHelpRequestDetail(String requestId) async {
    final row = await _client.from('help_requests').select(_helpSelect)
        .eq('id', requestId).maybeSingle();
    if (row == null) throw StateError('This request is no longer available.');
    final responses = await _client.from('help_responses').select(
      '*,author:profiles!help_responses_author_id_fkey(username,display_name,avatar_url)',
    ).eq('request_id', requestId)
      .order('is_accepted', ascending: false)
      .order('created_at');
    return HelpRequestDetail(
      request: HelpRequest.fromMap(row),
      responses: responses.map(HelpResponse.fromMap).toList(growable: false),
    );
  }

  Future<void> addHelpResponse({
    required String requestId,
    required String body,
    required String codeSnippet,
    String? repositoryUrl,
  }) async {
    final userId = currentUserId;
    if (userId == null) throw const AuthException('Sign in to share a solution.');
    await _client.from('help_responses').insert({
      'request_id': requestId,
      'author_id': userId,
      'body': body.trim(),
      'code_snippet': codeSnippet.trim(),
      'repository_url': _nullableUrl(repositoryUrl),
    });
  }

  Future<void> acceptHelpResponse(String responseId) async {
    await _client.rpc('accept_builder_help_response', params: {
      'p_response_id': responseId,
    });
  }

  Future<List<DevMission>> fetchMissions() async {
    final rows = await _client.from('dev_missions').select()
        .eq('is_published', true).order('starts_at', ascending: false).limit(20);
    return rows.map(DevMission.fromMap).toList(growable: false);
  }

  Future<List<MissionSubmission>> fetchMissionSubmissions(String missionId) async {
    final rows = await _client.from('mission_submissions').select(
          '*,author:profiles!mission_submissions_user_id_fkey(username,display_name,avatar_url)',
        )
        .eq('mission_id', missionId).order('submitted_at', ascending: false).limit(50);
    return rows.map(MissionSubmission.fromMap).toList(growable: false);
  }

  Future<void> submitMission({
    required String missionId,
    required String description,
    String? repositoryUrl,
    String? demoUrl,
  }) async {
    final userId = currentUserId;
    if (userId == null) throw const AuthException('Sign in to submit a mission.');
    await _client.from('mission_submissions').insert({
      'mission_id': missionId,
      'user_id': userId,
      'description': description.trim(),
      'repository_url': _nullableUrl(repositoryUrl),
      'demo_url': _nullableUrl(demoUrl),
    });
  }

  Future<BuilderReputation> fetchMyReputation() async {
    final result = await _client.rpc('get_builder_reputation');
    if (result is List && result.isNotEmpty) {
      return BuilderReputation.fromMap(Map<String, dynamic>.from(result.first));
    }
    if (result is Map) {
      return BuilderReputation.fromMap(Map<String, dynamic>.from(result));
    }
    return const BuilderReputation.empty();
  }

  Future<List<BuilderContributor>> fetchLeaderboard({int limit = 10}) async {
    final result = await _client.rpc('get_builder_leaderboard', params: {
      'p_limit': limit,
    });
    if (result is! List) return const [];
    return result.map((item) =>
      BuilderContributor.fromMap(Map<String, dynamic>.from(item))).toList(growable: false);
  }

  String? _nullableUrl(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }
}
