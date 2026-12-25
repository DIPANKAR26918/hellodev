import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/supabase_client_provider.dart';
import '../data/build_repository.dart';
import '../domain/build_models.dart';
import '../domain/daily_coding_problem.dart';

final buildRepositoryProvider = Provider<BuildRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : BuildRepository(client);
});

final builderProjectsProvider = FutureProvider<List<BuilderProject>>((ref) async {
  final repository = ref.watch(buildRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchProjects();
});

final myBuilderProjectsProvider = FutureProvider<List<BuilderProject>>((ref) async {
  final repository = ref.watch(buildRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchMyProjects();
});

final communityBuildUpdatesProvider =
    FutureProvider<List<CommunityBuildUpdate>>((ref) async {
  final repository = ref.watch(buildRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchCommunityBuildUpdates();
});

final builderProjectDetailProvider =
    FutureProvider.family<BuilderProjectDetail, String>((ref, projectId) async {
      final repository = ref.watch(buildRepositoryProvider);
      if (repository == null) {
        throw StateError('Connect to HelloDev to open this project.');
      }
      return repository.fetchProjectDetail(projectId);
    });

final helpRequestsProvider = FutureProvider<List<HelpRequest>>((ref) async {
  final repository = ref.watch(buildRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchHelpRequests();
});

final helpRequestDetailProvider =
    FutureProvider.family<HelpRequestDetail, String>((ref, requestId) async {
      final repository = ref.watch(buildRepositoryProvider);
      if (repository == null) {
        throw StateError('Connect to HelloDev to open this request.');
      }
      return repository.fetchHelpRequestDetail(requestId);
    });

final devMissionsProvider = FutureProvider<List<DevMission>>((ref) async {
  final repository = ref.watch(buildRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchMissions();
});

final missionSubmissionsProvider =
    FutureProvider.family<List<MissionSubmission>, String>((ref, missionId) async {
      final repository = ref.watch(buildRepositoryProvider);
      if (repository == null) return const [];
      return repository.fetchMissionSubmissions(missionId);
    });

final builderReputationProvider = FutureProvider<BuilderReputation>((ref) async {
  final repository = ref.watch(buildRepositoryProvider);
  if (repository == null) return const BuilderReputation.empty();
  return repository.fetchMyReputation();
});

final builderLeaderboardProvider =
    FutureProvider<List<BuilderContributor>>((ref) async {
      final repository = ref.watch(buildRepositoryProvider);
      if (repository == null) return const [];
      return repository.fetchLeaderboard();
    });

final dailyCodingProblemsProvider =
    FutureProvider<List<DailyCodingProblem>>((ref) async {
  final repository = ref.watch(buildRepositoryProvider);
  if (repository == null) return const [];
  return repository.fetchDailyCodingProblems();
});
  
final dailyProblemStatementProvider =
    FutureProvider.family<DailyProblemStatement, String>((ref, problemId) async {
  final repository = ref.watch(buildRepositoryProvider);
  if (repository == null) {
    throw StateError('Connect to HelloDev to read this problem.');
  }
  return repository.fetchDailyProblemStatement(problemId);
});

