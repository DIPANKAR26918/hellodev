import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/ranking/domain/coding_platform_connector.dart';
import 'package:hellodev/features/ranking/domain/developer_platform.dart';

void main() {
  group('Coding platform connector registry', () {
    test('uses provider-specific authorization strategies', () {
      final codeforces = codingPlatformConnectorFor('codeforces');
      final codechef = codingPlatformConnectorFor('codechef');
      final stackOverflow = codingPlatformConnectorFor('stackoverflow');

      expect(
        codeforces?.authorization,
        CodingPlatformAuthorization.openIdConnect,
      );
      expect(
        codechef?.authorization,
        CodingPlatformAuthorization.authorizationCode,
      );
      expect(
        stackOverflow?.authorization,
        CodingPlatformAuthorization.authorizationCodePkce,
      );
      expect(codeforces?.canConnect, isTrue);
      expect(codechef?.canConnect, isTrue);
      expect(stackOverflow?.canConnect, isTrue);
      expect(codeforces?.permissionSummary, contains('Read-only'));
      expect(codechef?.permissionSummary, contains('Read-only'));
      expect(stackOverflow?.permissionSummary, contains('Read-only'));
    });

    test('shows unsupported requested providers without fake connections', () {
      for (final provider in ['leetcode', 'geeksforgeeks']) {
        final connector = codingPlatformConnectorFor(provider);
        expect(connector, isNotNull);
        expect(connector!.canConnect, isFalse);
        expect(connector.availabilityReason, isNotEmpty);
        expect(
          connector.authorization,
          CodingPlatformAuthorization.unavailable,
        );
      }
      expect(codingPlatformConnectorFor('hackerrank'), isNull);
    });

    test('has no duplicate provider identifiers', () {
      final ids = codingPlatformConnectors
          .map((connector) => connector.platform)
          .toList();
      expect(ids.toSet().length, ids.length);
      expect(ids.length, 5);
    });
  });

  group('Developer rank tiers', () {
    test('maps every threshold to the expected rank', () {
      expect(DeveloperRankTier.fromPoints(0), DeveloperRankTier.rookie);
      expect(DeveloperRankTier.fromPoints(99), DeveloperRankTier.rookie);
      expect(DeveloperRankTier.fromPoints(100), DeveloperRankTier.builder);
      expect(DeveloperRankTier.fromPoints(350), DeveloperRankTier.solver);
      expect(DeveloperRankTier.fromPoints(800), DeveloperRankTier.engineer);
      expect(DeveloperRankTier.fromPoints(1600), DeveloperRankTier.architect);
      expect(DeveloperRankTier.fromPoints(3000), DeveloperRankTier.legend);
    });

    test('calculates progress and points to the next rank', () {
      final tier = DeveloperRankTier.fromPoints(175);
      expect(tier, DeveloperRankTier.builder);
      expect(tier.progressFor(175), closeTo(0.3, 0.0001));
      expect(tier.remainingFor(175), 175);
    });

    test('caps progress at the legend tier', () {
      expect(DeveloperRankTier.legend.progressFor(4500), 1);
      expect(DeveloperRankTier.legend.remainingFor(4500), 0);
    });
  });

  test('public profile links are not treated as verified identities', () {
    final account = DeveloperPlatformAccount.fromMap({
      'id': 'account-1',
      'platform': 'codeforces',
      'handle': 'someone_else',
      'profile_url': 'https://codeforces.com/profile/someone_else',
      'ownership_verified': false,
      'stats': {
        'platform_points': 500,
        'accepted_problems': 12,
      },
    });

    expect(account.ownershipVerified, isFalse);
    expect(account.platformPoints, 500);
    expect(account.metricSummary, contains('recent solves'));
  });

  test('a trusted server verification flag is parsed explicitly', () {
    final account = DeveloperPlatformAccount.fromMap({
      'id': 'account-2',
      'platform': 'stackoverflow',
      'handle': '12345',
      'profile_url': 'https://stackoverflow.com/users/12345',
      'ownership_verified': true,
      'stats': {'platform_points': 250},
    });

    expect(account.ownershipVerified, isTrue);
  });

  test('parses contribution events for the rewards history', () {
    final event = DeveloperContributionEvent.fromMap({
      'id': 'event-1',
      'event_type': 'accepted_solution',
      'points': 25,
      'created_at': '2026-12-21T10:00:00Z',
    });

    expect(event.title, 'Your solution was accepted');
    expect(event.description, contains('accepted solution'));
    expect(event.points, 25);
    expect(event.createdAt.year, 2026);
  });

  test('parses an external platform rank snapshot', () {
    final snapshot = DeveloperRankSnapshot.fromMap({
      'app_points': 120,
      'platform_points': 850,
      'total_points': 970,
      'accepted_solutions': 14,
      'questions_asked': 6,
      'solutions_shared': 10,
      'projects_joined': 2,
      'missions_submitted': 1,
      'posts_published': 5,
      'live_sessions_hosted': 3,
    });

    expect(snapshot.totalPoints, 970);
    expect(snapshot.platformPoints, 850);
    expect(snapshot.questionsAsked, 6);
    expect(snapshot.liveSessionsHosted, 3);
    expect(
      DeveloperRankTier.fromPoints(snapshot.totalPoints),
      DeveloperRankTier.engineer,
    );
  });
}
