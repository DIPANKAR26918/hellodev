import 'package:supabase_flutter/supabase_flutter.dart';

class GitHubAccount {
  const GitHubAccount({
    required this.identity,
    required this.username,
    required this.displayName,
    required this.avatarUrl,
  });

  final UserIdentity identity;
  final String? username;
  final String? displayName;
  final String? avatarUrl;

  String? get profileUrl =>
      username == null ? null : 'https://github.com/$username';

  factory GitHubAccount.fromIdentity(UserIdentity identity) {
    final data = identity.identityData ?? const <String, dynamic>{};
    return GitHubAccount(
      identity: identity,
      username: usernameFromIdentityData(data),
      displayName: _string(data['name']) ?? _string(data['full_name']),
      avatarUrl: _httpsUrl(data['avatar_url']),
    );
  }

  static String? usernameFromIdentityData(Map<String, dynamic> data) {
    for (final key in const [
      'user_name',
      'preferred_username',
      'login',
      'nickname',
    ]) {
      final rawValue = data[key];
      if (rawValue is! String || rawValue != rawValue.trim()) continue;
      final value = rawValue;
      if (_isValidUsername(value)) return value;
    }
    return null;
  }

  static bool _isValidUsername(String value) {
    if (value.isEmpty || value.length > 39) return false;

    bool isAlphaNumeric(int code) =>
        (code >= 48 && code <= 57) ||
        (code >= 65 && code <= 90) ||
        (code >= 97 && code <= 122);

    final codes = value.codeUnits;
    return isAlphaNumeric(codes.first) &&
        isAlphaNumeric(codes.last) &&
        codes.every((code) => isAlphaNumeric(code) || code == 45);
  }

  static String? _string(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _httpsUrl(Object? value) {
    final text = _string(value);
    if (text == null) return null;
    final uri = Uri.tryParse(text);
    if (uri == null || uri.scheme != 'https' || !uri.hasAuthority) {
      return null;
    }
    return uri.toString();
  }
}

class GitHubRepository {
  const GitHubRepository({
    required this.id,
    required this.name,
    required this.fullName,
    required this.htmlUrl,
    required this.description,
    required this.language,
    required this.stars,
    required this.forks,
    required this.topics,
    required this.updatedAt,
    required this.homepageUrl,
    required this.isFork,
  });

  final int id;
  final String name;
  final String fullName;
  final String htmlUrl;
  final String? description;
  final String? language;
  final int stars;
  final int forks;
  final List<String> topics;
  final DateTime? updatedAt;
  final String? homepageUrl;
  final bool isFork;

  List<String> get suggestedTechStack {
    final values = <String>[
      if (language != null && language!.isNotEmpty) language!,
      ...topics,
    ];
    final unique = <String>{};
    for (final value in values) {
      final normalized = value.trim();
      if (normalized.isNotEmpty) unique.add(normalized);
      if (unique.length == 8) break;
    }
    return unique.toList(growable: false);
  }

  String get suggestedProjectTitle {
    final normalized = name.trim();
    return normalized.length >= 3 ? normalized : '$normalized project';
  }

  String get suggestedProjectSummary {
    final text = description?.trim();
    final summary = text == null || text.isEmpty
        ? '${name.trim()} project imported from GitHub.'
        : text;
    if (summary.length <= 180) {
      return summary.length >= 10 ? summary : '$summary is a developer project.';
    }
    return '${summary.substring(0, 177).trimRight()}...';
  }

  factory GitHubRepository.fromMap(Map<String, dynamic> row) {
    final name = _requiredString(row['name'], 'name');
    final fullName = _requiredString(row['full_name'], 'full_name');
    final htmlUrl = _safeRepositoryUrl(row['html_url'], fullName);
    final rawTopics = row['topics'];
    final topics = rawTopics is List
        ? rawTopics.whereType<String>().map((value) => value.trim())
            .where((value) => value.isNotEmpty).toList(growable: false)
        : const <String>[];
    final homepage = _safeHttpsUrl(row['homepage']);

    return GitHubRepository(
      id: (row['id'] as num?)?.toInt() ?? 0,
      name: name,
      fullName: fullName,
      htmlUrl: htmlUrl,
      description: _optionalString(row['description']),
      language: _optionalString(row['language']),
      stars: (row['stargazers_count'] as num?)?.toInt() ?? 0,
      forks: (row['forks_count'] as num?)?.toInt() ?? 0,
      topics: topics,
      updatedAt: DateTime.tryParse(row['updated_at']?.toString() ?? ''),
      homepageUrl: homepage,
      isFork: row['fork'] == true,
    );
  }

  static String _requiredString(Object? value, String field) {
    if (value is String && value.trim().isNotEmpty) return value.trim();
    throw FormatException('GitHub repository is missing $field.');
  }

  static String? _optionalString(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String _safeRepositoryUrl(Object? value, String fullName) {
    final text = _optionalString(value);
    final uri = text == null ? null : Uri.tryParse(text);
    if (uri != null &&
        uri.scheme == 'https' &&
        uri.host.toLowerCase() == 'github.com' &&
        uri.userInfo.isEmpty) {
      return uri.toString();
    }
    final parts = fullName.split('/');
    if (parts.length == 2 &&
        parts.every((part) => RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(part))) {
      return 'https://github.com/$fullName';
    }
    throw const FormatException('GitHub returned an invalid repository URL.');
  }

  static String? _safeHttpsUrl(Object? value) {
    final text = _optionalString(value);
    if (text == null) return null;
    final uri = Uri.tryParse(text);
    if (uri == null ||
        uri.scheme != 'https' ||
        !uri.hasAuthority ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri.toString();
  }
}
)
              .hasMatch(value)) {
        return value;
      }
    }
    return null;
  }

  static String? _string(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _httpsUrl(Object? value) {
    final text = _string(value);
    if (text == null) return null;
    final uri = Uri.tryParse(text);
    if (uri == null || uri.scheme != 'https' || !uri.hasAuthority) {
      return null;
    }
    return uri.toString();
  }
}

class GitHubRepository {
  const GitHubRepository({
    required this.id,
    required this.name,
    required this.fullName,
    required this.htmlUrl,
    required this.description,
    required this.language,
    required this.stars,
    required this.forks,
    required this.topics,
    required this.updatedAt,
    required this.homepageUrl,
    required this.isFork,
  });

  final int id;
  final String name;
  final String fullName;
  final String htmlUrl;
  final String? description;
  final String? language;
  final int stars;
  final int forks;
  final List<String> topics;
  final DateTime? updatedAt;
  final String? homepageUrl;
  final bool isFork;

  List<String> get suggestedTechStack {
    final values = <String>[
      if (language != null && language!.isNotEmpty) language!,
      ...topics,
    ];
    final unique = <String>{};
    for (final value in values) {
      final normalized = value.trim();
      if (normalized.isNotEmpty) unique.add(normalized);
      if (unique.length == 8) break;
    }
    return unique.toList(growable: false);
  }

  String get suggestedProjectTitle {
    final normalized = name.trim();
    return normalized.length >= 3 ? normalized : '$normalized project';
  }

  String get suggestedProjectSummary {
    final text = description?.trim();
    final summary = text == null || text.isEmpty
        ? '${name.trim()} project imported from GitHub.'
        : text;
    if (summary.length <= 180) {
      return summary.length >= 10 ? summary : '$summary is a developer project.';
    }
    return '${summary.substring(0, 177).trimRight()}...';
  }

  factory GitHubRepository.fromMap(Map<String, dynamic> row) {
    final name = _requiredString(row['name'], 'name');
    final fullName = _requiredString(row['full_name'], 'full_name');
    final htmlUrl = _safeRepositoryUrl(row['html_url'], fullName);
    final rawTopics = row['topics'];
    final topics = rawTopics is List
        ? rawTopics.whereType<String>().map((value) => value.trim())
            .where((value) => value.isNotEmpty).toList(growable: false)
        : const <String>[];
    final homepage = _safeHttpsUrl(row['homepage']);

    return GitHubRepository(
      id: (row['id'] as num?)?.toInt() ?? 0,
      name: name,
      fullName: fullName,
      htmlUrl: htmlUrl,
      description: _optionalString(row['description']),
      language: _optionalString(row['language']),
      stars: (row['stargazers_count'] as num?)?.toInt() ?? 0,
      forks: (row['forks_count'] as num?)?.toInt() ?? 0,
      topics: topics,
      updatedAt: DateTime.tryParse(row['updated_at']?.toString() ?? ''),
      homepageUrl: homepage,
      isFork: row['fork'] == true,
    );
  }

  static String _requiredString(Object? value, String field) {
    if (value is String && value.trim().isNotEmpty) return value.trim();
    throw FormatException('GitHub repository is missing $field.');
  }

  static String? _optionalString(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String _safeRepositoryUrl(Object? value, String fullName) {
    final text = _optionalString(value);
    final uri = text == null ? null : Uri.tryParse(text);
    if (uri != null &&
        uri.scheme == 'https' &&
        uri.host.toLowerCase() == 'github.com' &&
        uri.userInfo.isEmpty) {
      return uri.toString();
    }
    final parts = fullName.split('/');
    if (parts.length == 2 &&
        parts.every((part) => RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(part))) {
      return 'https://github.com/$fullName';
    }
    throw const FormatException('GitHub returned an invalid repository URL.');
  }

  static String? _safeHttpsUrl(Object? value) {
    final text = _optionalString(value);
    if (text == null) return null;
    final uri = Uri.tryParse(text);
    if (uri == null ||
        uri.scheme != 'https' ||
        !uri.hasAuthority ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri.toString();
  }
}
