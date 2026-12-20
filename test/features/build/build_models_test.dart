import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/build/domain/build_models.dart';

void main() {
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
