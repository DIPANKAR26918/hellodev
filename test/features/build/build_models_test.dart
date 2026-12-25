import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/build/domain/build_models.dart';
import 'package:hellodev/features/build/domain/daily_coding_problem.dart';

void main() {
  group('Daily problem judge submissions', () {
    test('parses Codeforces result metadata returned by the Edge Function', () {
      final submission = DailyProblemSubmission.fromMap({
        'submissionId': 987654321,
        'handle': 'builder_one',
        'language': 'GNU C++17',
        'verdict': 'OK',
        'timeConsumedMillis': 31,
        'memoryConsumedBytes': 204800,
        'submittedAt': '2026-12-22T05:15:00Z',
        'sourceUrl': 'https://codeforces.com/contest/1/submission/987654321',
      });

      expect(submission.submissionId, 987654321);
      expect(submission.handle, 'builder_one');
      expect(submission.language, 'GNU C++17');
      expect(submission.accepted, isTrue);
      expect(submission.timeConsumedMillis, 31);
      expect(submission.memoryConsumedBytes, 204800);
      expect(submission.sourceUrl, contains('/submission/987654321'));
    });

    test('parses a stored database row and non-accepted verdict', () {
      final submission = DailyProblemSubmission.fromMap({
        'source_submission_id': 123,
        'platform_handle': 'contest_user',
        'programming_language': 'Python 3',
        'verdict': 'WRONG_ANSWER',
        'time_consumed_ms': 450,
        'memory_consumed_bytes': 409600,
        'submitted_at': '2026-12-22T05:20:00Z',
        'source_url': 'https://codeforces.com/contest/2/submission/123',
      });

      expect(submission.submissionId, 123);
      expect(submission.language, 'Python 3');
      expect(submission.accepted, isFalse);
      expect(submission.verdict, 'WRONG_ANSWER');
    });
  });

  group('Builder workspace models', () {
    test('parses a builder project and related public owner', () {
      final project = BuilderProject.fromMap({
        'id': 'project-1',
        'owner_id': 'user-1',
        'title': 'DevNotes',
        'summary': 'A shared notebook for developer teams.',
        'description': 'A longer project description.',
        'status': 'in_progress',
        'visibility': 'public',
        'tech_stack': ['Flutter', 'Supabase'],
        'seeking_roles': ['Backend developer', 'Tester'],
        'repository_url': 'https://github.com/example/devnotes',
        'demo_url': null,
        'created_at': '2026-12-20T10:00:00Z',
        'owner': {
          'username': 'builder_one',
          'display_name': 'Builder One',
          'avatar_url': null,
        },
      });

      expect(project.id, 'project-1');
      expect(project.ownerId, 'user-1');
      expect(project.ownerUsername, 'builder_one');
      expect(project.techStack, ['Flutter', 'Supabase']);
      expect(project.seekingRoles, ['Backend developer', 'Tester']);
      expect(project.status, 'in_progress');
    });

    test('parses a project milestone update with its author', () {
      final update = ProjectUpdate.fromMap({
        'id': 'update-1',
        'project_id': 'project-1',
        'author_id': 'user-1',
        'update_type': 'milestone',
        'title': 'First working prototype',
        'body': 'The first end-to-end flow is now working.',
        'repository_url': null,
        'demo_url': 'https://example.com/demo',
        'created_at': '2026-12-20T10:00:00Z',
        'author': {
          'username': 'builder_one',
          'display_name': 'Builder One',
          'avatar_url': null,
        },
      });

      expect(update.updateType, 'milestone');
      expect(update.title, 'First working prototype');
      expect(update.authorUsername, 'builder_one');
      expect(update.demoUrl, 'https://example.com/demo');
    });

    test('parses a help request with safe author fallbacks', () {
      final request = HelpRequest.fromMap({
        'id': 'help-1',
        'author_id': 'user-2',
        'request_type': 'code_review',
        'title': 'Review my authentication flow',
        'description': 'I would appreciate feedback on this auth implementation.',
        'tech_stack': ['Flutter', 'Supabase Auth'],
        'code_snippet': 'final session = client.auth.currentSession;',
        'repository_url': null,
        'status': 'open',
        'created_at': '2026-12-20T10:00:00Z',
        'author': {
          'username': 'review_seeker',
          'display_name': 'Review Seeker',
          'avatar_url': null,
        },
      });

      expect(request.requestType, 'code_review');
      expect(request.authorUsername, 'review_seeker');
      expect(request.techStack, contains('Supabase Auth'));
      expect(request.status, 'open');
    });

    test('parses a community build update with project and author', () {
      final update = CommunityBuildUpdate.fromMap({
        'id': 'update-2',
        'project_id': 'project-2',
        'author_id': 'user-3',
        'update_type': 'release',
        'title': 'First public release',
        'body': 'The first usable version is now live for testing.',
        'repository_url': 'https://github.com/example/project',
        'demo_url': 'https://example.com',
        'created_at': '2026-12-24T10:00:00Z',
        'author': {
          'username': 'shipper',
          'display_name': 'Shipper',
          'avatar_url': null,
        },
        'project': {
          'title': 'Project Atlas',
          'visibility': 'public',
        },
      });

      expect(update.projectTitle, 'Project Atlas');
      expect(update.authorUsername, 'shipper');
      expect(update.updateType, 'release');
      expect(update.title, 'First public release');
      expect(update.projectId, 'project-2');
    });

    test('parses contribution reputation totals', () {
      final reputation = BuilderReputation.fromMap({
        'points': 40,
        'accepted_solutions': 1,
        'projects_joined': 1,
        'missions_submitted': 2,
      });

      expect(reputation.points, 40);
      expect(reputation.acceptedSolutions, 1);
      expect(reputation.projectsJoined, 1);
      expect(reputation.missionsSubmitted, 2);
    });

    test('uses an empty safe reputation when there is no activity', () {
      const reputation = BuilderReputation.empty();

      expect(reputation.points, 0);
      expect(reputation.acceptedSolutions, 0);
      expect(reputation.projectsJoined, 0);
      expect(reputation.missionsSubmitted, 0);
    });
  });
}
