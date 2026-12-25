import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/build_models.dart';
import '../domain/daily_coding_problem.dart';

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

  Future<List<BuilderProject>> fetchMyProjects({int limit = 10}) async {
    final userId = currentUserId;
    if (userId == null) return const [];
    final rows = await _client
        .from('builder_projects')
        .select(_projectSelect)
        .eq('owner_id', userId)
        .order('updated_at', ascending: false)
        .limit(limit);
    return rows.map(BuilderProject.fromMap).toList(growable: false);
  }

  Future<List<CommunityBuildUpdate>> fetchCommunityBuildUpdates({
    int limit = 12,
  }) async {
    final rows = await _client
        .from('project_updates')
        .select(
          'id,project_id,author_id,update_type,title,body,repository_url,'
          'demo_url,created_at,'
          'author:profiles!project_updates_author_id_fkey(username,display_name,avatar_url),'
          'project:builder_projects!inner(title,visibility)',
        )
        .eq('project.visibility', 'public')
        .order('created_at', ascending: false)
        .limit(limit);
    return rows
        .map(CommunityBuildUpdate.fromMap)
        .toList(growable: false);
  }

  Future<BuilderProjectDetail> fetchProjectDetail(String projectId) async {
    final row = await _client
        .from('builder_projects')
        .select(_projectSelect)
        .eq('id', projectId)
        .maybeSingle();
    if (row == null) {
      throw StateError('This project is no longer available.');
    }

    final userId = currentUserId;
    final values = await Future.wait<Object?>([
      _client.from('project_members').select(
        'project_id,user_id,role,joined_at,profile:profiles!project_members_user_id_fkey(username,display_name,avatar_url)',
      ).eq('project_id', projectId).order('joined_at'),
      _client.from('project_tasks').select().eq('project_id', projectId).order('created_at'),
      _client.from('project_join_requests').select(
        'id,project_id,requester_id,requested_role,message,status,created_at,requester:profiles!project_join_requests_requester_id_fkey(username,display_name,avatar_url)',
      ).eq('project_id', projectId).eq('status', 'pending').order('created_at', ascending: false),
      _client.from('project_updates').select(
        '*,author:profiles!project_updates_author_id_fkey(username,display_name,avatar_url)',
      ).eq('project_id', projectId).order('created_at', ascending: false),
      _client.from('project_discussion_posts').select(
        '*,author:profiles!project_discussion_posts_author_id_fkey(username,display_name,avatar_url)',
      ).eq('project_id', projectId).order('created_at', ascending: false).limit(40),
      _client.from('project_resources').select()
          .eq('project_id', projectId).order('created_at', ascending: false),
      userId == null
          ? Future<Map<String, dynamic>?>.value(null)
          : _client.from('project_join_requests').select('status')
              .eq('project_id', projectId).eq('requester_id', userId).maybeSingle(),
    ]);

    return BuilderProjectDetail(
      project: BuilderProject.fromMap(row),
      members: (values[0] as List).map((item) =>
        ProjectMember.fromMap(Map<String, dynamic>.from(item as Map))).toList(growable: false),
      tasks: (values[1] as List).map((item) =>
        ProjectTask.fromMap(Map<String, dynamic>.from(item as Map))).toList(growable: false),
      pendingRequests: (values[2] as List).map((item) =>
        ProjectJoinRequest.fromMap(Map<String, dynamic>.from(item as Map))).toList(growable: false),
      updates: (values[3] as List).map((item) =>
        ProjectUpdate.fromMap(Map<String, dynamic>.from(item as Map))).toList(growable: false),
      discussion: (values[4] as List).map((item) =>
        ProjectDiscussionPost.fromMap(Map<String, dynamic>.from(item as Map))).toList(growable: false),
      resources: (values[5] as List).map((item) =>
        ProjectResource.fromMap(Map<String, dynamic>.from(item as Map))).toList(growable: false),
      myRequestStatus: (values[6] as Map<String, dynamic>?)?['status'] as String?,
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
    if (userId == null) {
      throw const AuthException('Sign in to create a project.');
    }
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
    if (currentUserId == null) {
      throw const AuthException('Sign in to request access.');
    }
    await _client.rpc<void>('request_to_join_builder_project', params: {
      'p_project_id': projectId,
      'p_requested_role': requestedRole.trim(),
      'p_message': message.trim(),
    });
  }

  Future<void> respondToJoinRequest({
    required String requestId,
    required bool accept,
  }) async {
    await _client.rpc<void>('respond_to_builder_join_request', params: {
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
    if (userId == null) {
      throw const AuthException('Sign in to add a task.');
    }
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

  Future<void> addProjectUpdate({
    required String projectId,
    required String updateType,
    required String title,
    required String body,
    String? repositoryUrl,
    String? demoUrl,
  }) async {
    final userId = currentUserId;
    if (userId == null) {
      throw const AuthException('Sign in to post a build update.');
    }
    await _client.from('project_updates').insert({
      'project_id': projectId,
      'author_id': userId,
      'update_type': updateType,
      'title': title.trim(),
      'body': body.trim(),
      'repository_url': _nullableUrl(repositoryUrl),
      'demo_url': _nullableUrl(demoUrl),
    });
  }

  Future<void> addProjectDiscussionPost({
    required String projectId,
    required String body,
  }) async {
    final userId = currentUserId;
    if (userId == null) {
      throw const AuthException('Sign in to join the discussion.');
    }
    await _client.from('project_discussion_posts').insert({
      'project_id': projectId,
      'author_id': userId,
      'body': body.trim(),
    });
  }

  Future<void> addProjectResource({
    required String projectId,
    required String resourceType,
    required String title,
    required String url,
  }) async {
    final userId = currentUserId;
    if (userId == null) {
      throw const AuthException('Sign in to share a resource.');
    }
    await _client.from('project_resources').insert({
      'project_id': projectId,
      'added_by': userId,
      'resource_type': resourceType,
      'title': title.trim(),
      'url': url.trim(),
    });
  }

  Future<void> removeProjectResource(String resourceId) async {
    await _client.from('project_resources').delete().eq('id', resourceId);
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
    if (userId == null) {
      throw const AuthException('Sign in to ask for help.');
    }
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
    if (row == null) {
      throw StateError('This request is no longer available.');
    }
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
    if (userId == null) {
      throw const AuthException('Sign in to share a solution.');
    }
    await _client.from('help_responses').insert({
      'request_id': requestId,
      'author_id': userId,
      'body': body.trim(),
      'code_snippet': codeSnippet.trim(),
      'repository_url': _nullableUrl(repositoryUrl),
    });
  }

  Future<void> acceptHelpResponse(String responseId) async {
    await _client.rpc<void>('accept_builder_help_response', params: {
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
    if (userId == null) {
      throw const AuthException('Sign in to submit a mission.');
    }
    await _client.from('mission_submissions').insert({
      'mission_id': missionId,
      'user_id': userId,
      'description': description.trim(),
      'repository_url': _nullableUrl(repositoryUrl),
      'demo_url': _nullableUrl(demoUrl),
    });
  }

  Future<BuilderReputation> fetchMyReputation() async {
    final result = await _client.rpc<List<dynamic>>('get_builder_reputation');
    if (result.isEmpty) {
      return const BuilderReputation.empty();
    }
    final first = result.first;
    if (first is! Map) {
      return const BuilderReputation.empty();
    }
    return BuilderReputation.fromMap(Map<String, dynamic>.from(first));
  }

  Future<List<BuilderContributor>> fetchLeaderboard({int limit = 10}) async {
    final result = await _client.rpc<List<dynamic>>('get_builder_leaderboard', params: {
      'p_limit': limit,
    });
    return result.map((item) =>
      BuilderContributor.fromMap(Map<String, dynamic>.from(item as Map))).toList(growable: false);
  }

  Future<List<DailyCodingProblem>> fetchDailyCodingProblems({
    DateTime? date,
  }) async {
    final day = (date ?? DateTime.now().toUtc()).toUtc();
    final dayKey =
        '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    final rows = await _client
        .from('daily_coding_problems')
        .select(
          'id,source,source_problem_id,problem_date,name,source_url,rating,tags,solved_count,featured_score',
        )
        .eq('problem_date', dayKey)
        .eq('is_active', true)
        .order('featured_score', ascending: false)
        .order('source_order')
        .limit(20);
    return rows
        .map(DailyCodingProblem.fromMap)
        .toList(growable: false);
  }

  
  Future<DailyProblemStatement> fetchDailyProblemStatement(String problemId) async {
    final row = await _client
        .from('daily_coding_problems')
        .select('source,source_problem_id,name')
        .eq('id', problemId)
        .single();
    final response = await _client.functions.invoke(
      'daily-problem-statement',
      body: {
        'source': row['source'],
        'sourceProblemId': row['source_problem_id'],
        'name': row['name'],
      },
    );
    if (response.status < 200 || response.status >= 300) {
      final data = response.data;
      final message = data is Map ? data['error']?.toString() : null;
      throw StateError(message ?? 'Could not load this problem statement.');
    }
    if (response.data is! Map) {
      throw const FormatException('The problem statement service returned invalid data.');
    }
    return DailyProblemStatement.fromMap(
      Map<String, dynamic>.from(response.data as Map),
    );
  }

  Future<String?> fetchDailyProblemDraft(String problemId) async {
    final userId = currentUserId;
    if (userId == null) return null;
    final row = await _client
        .from('daily_problem_drafts')
        .select('source_code')
        .eq('problem_id', problemId)
        .eq('user_id', userId)
        .maybeSingle();
    return row?['source_code'] as String?;
  }

  Future<Map<String, dynamic>?> fetchDailyProblemDraftRecord(
    String problemId,
  ) async {
    final userId = currentUserId;
    if (userId == null) return null;
    final row = await _client
        .from('daily_problem_drafts')
        .select('language,source_code,updated_at')
        .eq('problem_id', problemId)
        .eq('user_id', userId)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  Future<void> saveDailyProblemDraft({
    required String problemId,
    required String language,
    required String sourceCode,
  }) async {
    final userId = currentUserId;
    if (userId == null) {
      throw const AuthException('Sign in to save your coding draft.');
    }
    if (sourceCode.length > 200000) {
      throw ArgumentError('Your draft is too large to save.');
    }
    await _client.from('daily_problem_drafts').upsert({
      'problem_id': problemId,
      'user_id': userId,
      'language': language.trim(),
      'source_code': sourceCode,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'problem_id,user_id');
  }

  Future<void> recordDailyProblemSourceClick(String problemId) async {
    final userId = currentUserId;
    if (userId == null) {
      throw const AuthException('Sign in before opening a coding problem.');
    }
    await _client.from('daily_problem_source_clicks').insert({
      'problem_id': problemId,
      'user_id': userId,
    });
  }

  Future<DailyProblemSubmission?> fetchLatestDailyProblemSubmission(
    String problemId,
  ) async {
    final userId = currentUserId;
    if (userId == null) return null;
    final rows = await _client
        .from('daily_problem_submissions')
        .select(
          'source_submission_id,platform_handle,programming_language,verdict,'
          'time_consumed_ms,memory_consumed_bytes,submitted_at,source_url',
        )
        .eq('problem_id', problemId)
        .eq('user_id', userId)
        .order('submitted_at', ascending: false)
        .limit(1);
    if (rows.isEmpty) return null;
    return DailyProblemSubmission.fromMap(
      Map<String, dynamic>.from(rows.first),
    );
  }

  Future<DailyProblemSubmission?> refreshCodeforcesSubmission({
    required String problemId,
  }) async {
    if (currentUserId == null) {
      throw const AuthException('Sign in to check your official submission.');
    }
    final response = await _client.functions.invoke(
      'sync-codeforces-problem-submission',
      body: {'problemId': problemId},
    );
    if (response.status < 200 || response.status >= 300) {
      final data = response.data;
      final message = data is Map ? data['error']?.toString() : null;
      throw StateError(message ?? 'Could not check the Codeforces submission.');
    }
    if (response.data is! Map) {
      throw StateError('The Codeforces submission service returned an invalid response.');
    }
    final data = Map<String, dynamic>.from(response.data as Map);
    if (data['found'] != true) return null;
    final submission = data['submission'];
    if (submission is! Map) {
      throw StateError('The official judge result was incomplete.');
    }
    return DailyProblemSubmission.fromMap(
      Map<String, dynamic>.from(submission),
    );
  }

  String? _nullableUrl(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }
}
