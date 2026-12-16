abstract final class ProfileValidation {
  static final _usernamePattern = RegExp(r'^[a-z0-9_]{3,20}$');

  static String normalizeUsername(String value) => value.trim().toLowerCase();

  static String? usernameError(String value) {
    final username = normalizeUsername(value);

    if (username.isEmpty) {
      return 'Choose a username.';
    }
    if (!_usernamePattern.hasMatch(username)) {
      return 'Use 3–20 letters, numbers, or underscores.';
    }
    return null;
  }

  static String? displayNameError(String value) {
    final name = value.trim();
    if (name.isEmpty) {
      return 'Enter a display name.';
    }
    if (name.length > 60) {
      return 'Keep your display name within 60 characters.';
    }
    return null;
  }

  static String? bioError(String value) {
    if (value.length > 280) {
      return 'Keep your bio within 280 characters.';
    }
    return null;
  }

  static String? urlError(String value) {
    if (value.trim().isEmpty) {
      return null;
    }
    return normalizeOptionalUrl(value) == null
        ? 'Enter a valid HTTP or HTTPS URL.'
        : null;
  }

  static String? normalizeOptionalUrl(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return null;
    }

    final candidate = trimmed.contains('://') ? trimmed : 'https://' + trimmed;
    final uri = Uri.tryParse(candidate);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }

    return uri.toString();
  }

  static List<String> parseTechStack(String value) {
    final seen = <String>{};
    final result = <String>[];

    for (final item in value.split(',')) {
      final trimmed = item.trim();
      if (trimmed.isEmpty) {
        continue;
      }

      final key = trimmed.toLowerCase();
      if (seen.add(key) && result.length < 12) {
        result.add(trimmed);
      }
    }

    return result;
  }
}
