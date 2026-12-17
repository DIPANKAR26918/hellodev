String? validatePostTitle(String? value, {bool required = false}) {
  final title = value?.trim() ?? '';
  if (title.isEmpty) {
    return required ? 'Add a title for this project.' : null;
  }
  if (title.length > 120) return 'Keep the title within 120 characters.';
  return null;
}

String? validatePostBody(String? value) {
  final body = value?.trim() ?? '';
  if (body.isEmpty) return 'Write something before publishing.';
  if (body.length > 3000) return 'Keep the post within 3,000 characters.';
  return null;
}

String? validatePostUrl(String? value) {
  final url = value?.trim() ?? '';
  if (url.isEmpty) return null;

  final uri = Uri.tryParse(url);
  if (uri == null ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      !{'http', 'https'}.contains(uri.scheme.toLowerCase())) {
    return 'Enter a valid http:// or https:// link.';
  }
  return null;
}

List<String> normalizeTechStack(String? value) {
  final seen = <String>{};
  final items = (value ?? '')
      .split(',')
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .where((item) => seen.add(item.toLowerCase()));
  return items.toList(growable: false);
}

String? validateTechStack(String? value) {
  if (normalizeTechStack(value).length > 8) {
    return 'Choose up to 8 technologies.';
  }
  return null;
}
