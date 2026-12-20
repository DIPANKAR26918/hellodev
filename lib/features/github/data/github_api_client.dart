import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/github_models.dart';

class GitHubApiException implements Exception {
  const GitHubApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class GitHubApiClient {
  GitHubApiClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<List<GitHubRepository>> fetchPublicRepositories(
    String username,
  ) async {
    final normalized = username.trim();
    if (!RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9-]{0,37}[A-Za-z0-9])?$')
        .hasMatch(normalized)) {
      throw const GitHubApiException('This GitHub username is not valid.');
    }

    final uri = Uri.https(
      'api.github.com',
      '/users/' + normalized + '/repos',
      const {
        'type': 'owner',
        'sort': 'updated',
        'direction': 'desc',
        'per_page': '100',
      },
    );

    final http.Response response;
    try {
      response = await _client.get(
        uri,
        headers: const {
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
          'User-Agent': 'HelloDev',
        },
      ).timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const GitHubApiException(
        'GitHub is taking too long to respond. Try again.',
      );
    } on http.ClientException {
      throw const GitHubApiException(
        'Could not reach GitHub. Check your connection and try again.',
      );
    }

    if (response.statusCode == 403 || response.statusCode == 429) {
      throw const GitHubApiException(
        'GitHub is temporarily limiting public API requests. Try again later.',
      );
    }
    if (response.statusCode == 404) {
      throw const GitHubApiException(
        'This GitHub profile could not be found.',
      );
    }
    if (response.statusCode != 200) {
      throw GitHubApiException(
        'GitHub could not load repositories (HTTP ' +
            response.statusCode.toString() +
            ').',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const GitHubApiException(
        'GitHub returned an unreadable response. Try again.',
      );
    }
    if (decoded is! List) {
      throw const GitHubApiException(
        'GitHub returned an unexpected repository response.',
      );
    }

    final repositories = <GitHubRepository>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final row = Map<String, dynamic>.from(item);
      if (row['private'] == true) continue;
      try {
        repositories.add(GitHubRepository.fromMap(row));
      } on FormatException {
        // Ignore malformed repository rows without failing the whole list.
      }
    }
    return repositories;
  }

  void close() => _client.close();
}
