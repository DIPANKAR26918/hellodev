String normalizeUsername(String value) => value.trim().toLowerCase();

String? validateUsername(String? value) {
  final username = normalizeUsername(value ?? '');
  if (username.isEmpty) return 'Choose a username.';
  if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(username)) {
    return 'Use 3–20 lowercase letters, numbers, or underscores.';
  }
  return null;
}

String? validateDisplayName(String? value) {
  final displayName = value?.trim() ?? '';
  if (displayName.isEmpty) return 'Enter your display name.';
  if (displayName.length > 60) return 'Keep your name under 60 characters.';
  return null;
}

String? validateEmail(String? value) {
  final email = value?.trim() ?? '';
  if (email.isEmpty) return 'Enter your email address.';
  if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
    return 'Enter a valid email address.';
  }
  return null;
}

String? validatePassword(String? value) {
  final password = value ?? '';
  if (password.isEmpty) return 'Enter your password.';
  if (password.length < 8) return 'Use at least 8 characters.';
  return null;
}

String? validateOptionalHttpsUrl(String? value) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(text);
  if (uri == null ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      uri.scheme != 'https') {
    return 'Enter a full HTTPS URL.';
  }
  return null;
}
