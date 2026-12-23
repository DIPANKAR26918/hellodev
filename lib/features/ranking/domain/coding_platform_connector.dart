enum CodingPlatformAuthorization {
  openIdConnect,
  authorizationCodePkce,
}

class CodingPlatformConnector {
  const CodingPlatformConnector({
    required this.platform,
    required this.name,
    required this.mark,
    required this.description,
    required this.authorization,
    required this.scopes,
  });

  final String platform;
  final String name;
  final String mark;
  final String description;
  final CodingPlatformAuthorization authorization;
  final String scopes;

  String get authorizationLabel => switch (authorization) {
    CodingPlatformAuthorization.openIdConnect => 'OpenID Connect',
    CodingPlatformAuthorization.authorizationCodePkce => 'OAuth 2.0 · PKCE',
  };
}

/// Provider-specific adapters behind one consistent Connect / Refresh /
/// Disconnect experience. Each provider retains its own authorization flow.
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
    platform: 'stackoverflow',
    name: 'Stack Overflow',
    mark: 'SO',
    description: 'Reputation, answers and questions',
    authorization: CodingPlatformAuthorization.authorizationCodePkce,
    scopes: '',
  ),
];

CodingPlatformConnector? codingPlatformConnectorFor(String platform) {
  for (final connector in codingPlatformConnectors) {
    if (connector.platform == platform) return connector;
  }
  return null;
}
