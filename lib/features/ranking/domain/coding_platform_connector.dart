enum CodingPlatformAuthorization {
  openIdConnect,
  authorizationCodePkce,
  authorizationCode,
  unavailable,
}

class CodingPlatformConnector {
  const CodingPlatformConnector({
    required this.platform,
    required this.name,
    required this.mark,
    required this.description,
    required this.authorization,
    required this.scopes,
    this.availabilityReason,
  });

  final String platform;
  final String name;
  final String mark;
  final String description;
  final CodingPlatformAuthorization authorization;
  final String scopes;

  /// Null means the provider has a supported identity-verification route.
  /// Unavailable providers remain visible, but the app never fakes a login.
  final String? availabilityReason;

  bool get canConnect => availabilityReason == null;

  String get authorizationLabel => switch (authorization) {
    CodingPlatformAuthorization.openIdConnect => 'OpenID Connect',
    CodingPlatformAuthorization.authorizationCodePkce => 'OAuth 2.0 · PKCE',
    CodingPlatformAuthorization.authorizationCode => 'OAuth 2.0 · Authorization Code',
    CodingPlatformAuthorization.unavailable => 'Official connection unavailable',
  };
}

/// Common lifecycle, provider-specific authorization adapters.
///
/// Only providers with a documented, user-authorized identity route are
/// connectable. Unsupported providers have an explicit reason and no fallback
/// to pasted URLs, password collection, cookies or scraping.
const codingPlatformConnectors = <CodingPlatformConnector>[
  CodingPlatformConnector(
    platform: 'codeforces',
    name: 'Codeforces',
    mark: 'CF',
    description: 'Rating, contests and accepted submissions',
    authorization: CodingPlatformAuthorization.openIdConnect,
    scopes: 'openid',
  ),
  CodingPlatformConnector(
    platform: 'codechef',
    name: 'CodeChef',
    mark: 'CC',
    description: 'Rating, global rank and solved problems',
    authorization: CodingPlatformAuthorization.authorizationCode,
    scopes: 'public',
  ),
  CodingPlatformConnector(
    platform: 'stackoverflow',
    name: 'Stack Overflow',
    mark: 'SO',
    description: 'Reputation, answers and questions',
    authorization: CodingPlatformAuthorization.authorizationCodePkce,
    scopes: '',
  ),
  CodingPlatformConnector(
    platform: 'leetcode',
    name: 'LeetCode',
    mark: 'LC',
    description: 'Problem-solving profile and contest performance',
    authorization: CodingPlatformAuthorization.unavailable,
    availabilityReason:
        'LeetCode does not provide a documented public OAuth/API for this use. HelloDev will not use private endpoints, cookies or scraping.',
  ),
  CodingPlatformConnector(
    platform: 'geeksforgeeks',
    name: 'GeeksforGeeks',
    mark: 'GFG',
    description: 'Practice profile and coding scores',
    authorization: CodingPlatformAuthorization.unavailable,
    availabilityReason:
        'GeeksforGeeks has no verified public account OAuth/API contract available to HelloDev yet. Manual profile claims are disabled.',
  ),
  CodingPlatformConnector(
    platform: 'hackerrank',
    name: 'HackerRank',
    mark: 'HR',
    description: 'Skills, challenges and certifications',
    authorization: CodingPlatformAuthorization.unavailable,
    availabilityReason:
        'HackerRank OAuth/API access is for Work and Enterprise organisation integrations, not personal competitive-programming profile linking.',
  ),
];

CodingPlatformConnector? codingPlatformConnectorFor(String platform) {
  for (final connector in codingPlatformConnectors) {
    if (connector.platform == platform) return connector;
  }
  return null;
}
