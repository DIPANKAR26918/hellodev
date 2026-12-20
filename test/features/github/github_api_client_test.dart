import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/github/data/github_api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('GitHubApiClient', () {
    test('loads public owned repositories and omits private rows', () async {
      late Uri requestedUri;
      late Map<String, String> requestedHeaders;
      final client = GitHubApiClient(
        client: MockClient((request) async {
          requestedUri = request.url;
          requestedHeaders = request.headers;
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'name': 'public-project',
                'full_name': 'builder/public-project',
                'html_url': 'https://github.com/builder/public-project',
                'private': false,
                'language': 'Dart',
                'stargazers_count': 5,
                'forks_count': 1,
                'topics': ['flutter'],
              },
              {
                'id': 2,
                'name': 'private-project',
                'full_name': 'builder/private-project',
                'html_url': 'https://github.com/builder/private-project',
                'private': true,
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final repositories =
          await client.fetchPublicRepositories('builder');

      expect(requestedUri.host, 'api.github.com');
      expect(requestedUri.path, '/users/builder/repos');
      expect(requestedUri.queryParameters['type'], 'owner');
      expect(requestedUri.queryParameters['sort'], 'updated');
      expect(requestedUri.queryParameters['per_page'], '100');
      expect(requestedHeaders['Accept'], 'application/vnd.github+json');
      expect(repositories, hasLength(1));
      expect(repositories.single.name, 'public-project');
      expect(repositories.single.suggestedTechStack, ['Dart', 'flutter']);

      client.close();
    });

    test('rejects invalid usernames before making a request', () async {
      var requested = false;
      final client = GitHubApiClient(
        client: MockClient((request) async {
          requested = true;
          return http.Response('[]', 200);
        }),
      );

      await expectLater(
        client.fetchPublicRepositories('not/a/username'),
        throwsA(isA<GitHubApiException>()),
      );
      expect(requested, isFalse);
      client.close();
    });

    test('reports unauthenticated GitHub API rate limits clearly', () async {
      final client = GitHubApiClient(
        client: MockClient((request) async => http.Response('{}', 403)),
      );

      await expectLater(
        client.fetchPublicRepositories('builder'),
        throwsA(
          isA<GitHubApiException>().having(
            (error) => error.message,
            'message',
            contains('limiting public API requests'),
          ),
        ),
      );
      client.close();
    });

    test('reports a missing public GitHub profile', () async {
      final client = GitHubApiClient(
        client: MockClient((request) async => http.Response('{}', 404)),
      );

      await expectLater(
        client.fetchPublicRepositories('missing-user'),
        throwsA(
          isA<GitHubApiException>().having(
            (error) => error.message,
            'message',
            contains('could not be found'),
          ),
        ),
      );
      client.close();
    });
  });
}
