import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/github/domain/github_models.dart';

void main() {
  group('GitHub account parsing', () {
    test('reads a valid GitHub username from provider identity data', () {
      expect(
        GitHubAccount.usernameFromIdentityData({
          'user_name': 'dipankar-dev',
          'preferred_username': 'fallback',
        }),
        'dipankar-dev',
      );
    });

    test('rejects malformed provider usernames', () {
      expect(
        GitHubAccount.usernameFromIdentityData({'user_name': 'not/a-user'}),
        isNull,
      );
      expect(
        GitHubAccount.usernameFromIdentityData({'login': ' spaces '}),
        isNull,
      );
      expect(
        GitHubAccount.usernameFromIdentityData({'user_name': ' valid-user '}),
        isNull,
      );
    });
  });

  group('GitHubRepository', () {
    test('parses public repository details and suggested Builder metadata', () {
      final repository = GitHubRepository.fromMap({
        'id': 123,
        'name': 'hello-world',
        'full_name': 'dipankar-dev/hello-world',
        'html_url': 'https://github.com/dipankar-dev/hello-world',
        'description': 'A developer collaboration project.',
        'language': 'Dart',
        'stargazers_count': 14,
        'forks_count': 3,
        'topics': ['flutter', 'supabase', 'flutter'],
        'updated_at': '2026-12-20T10:00:00Z',
        'homepage': 'https://hellodev.example',
        'fork': false,
      });

      expect(repository.id, 123);
      expect(repository.fullName, 'dipankar-dev/hello-world');
      expect(repository.stars, 14);
      expect(repository.forks, 3);
      expect(repository.suggestedTechStack, ['Dart', 'flutter', 'supabase']);
      expect(repository.suggestedProjectTitle, 'hello-world');
      expect(repository.suggestedProjectSummary,
          'A developer collaboration project.');
      expect(repository.htmlUrl,
          'https://github.com/dipankar-dev/hello-world');
      expect(repository.homepageUrl, 'https://hellodev.example');
      expect(repository.isFork, isFalse);
    });

    test('falls back to a safe repository URL and rejects unsafe homepage URLs',
        () {
      final repository = GitHubRepository.fromMap({
        'name': 'demo-app',
        'full_name': 'builder/demo-app',
        'html_url': 'javascript:alert(1)',
        'homepage': 'http://unsafe.example',
      });

      expect(repository.htmlUrl, 'https://github.com/builder/demo-app');
      expect(repository.homepageUrl, isNull);
    });

    test('keeps the suggested project summary within database constraints', () {
      final repository = GitHubRepository.fromMap({
        'name': 'long-description',
        'full_name': 'builder/long-description',
        'description': List.filled(30, 'A very long project description').join(' '),
      });

      expect(repository.suggestedProjectSummary.length, lessThanOrEqualTo(180));
      expect(repository.suggestedProjectSummary.length, greaterThanOrEqualTo(10));
    });

    test('rejects a malformed repository identity', () {
      expect(
        () => GitHubRepository.fromMap({
          'name': 'missing-owner',
          'full_name': 'not/a/valid/slug',
        }),
        throwsFormatException,
      );
    });
  });
}
