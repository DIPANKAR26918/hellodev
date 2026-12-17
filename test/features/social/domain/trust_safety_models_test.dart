import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/social/domain/trust_safety_models.dart';

void main() {
  group('Trust and Safety models', () {
    test('parses account summaries safely', () {
      final account = SafetyAccount.fromMap({
        'id': 'user-1',
        'username': 'builder',
        'display_name': 'Builder',
        'avatar_url': null,
      });

      expect(account.id, 'user-1');
      expect(account.username, 'builder');
      expect(account.displayName, 'Builder');
      expect(account.avatarUrl, isNull);
    });

    test('parses moderation report priority and report volume', () {
      final report = ModerationQueueReport.fromMap({
        'report_id': 'report-1',
        'target_type': 'post',
        'target_id': 'post-1',
        'reason': 'spam',
        'details': '',
        'status': 'open',
        'priority': 3,
        'report_count': 5,
        'created_at': '2026-12-18T10:00:00Z',
        'target_author_id': 'user-2',
        'target_preview': 'Repeated spam',
      });

      expect(report.id, 'report-1');
      expect(report.priority, 3);
      expect(report.reportCount, 5);
      expect(report.targetAuthorId, 'user-2');
      expect(report.preview, 'Repeated spam');
    });

    test('parses active restriction boundaries', () {
      final restriction = ActiveAccountRestriction.fromMap({
        'scope': 'commenting',
        'reason_code': 'harassment',
        'starts_at': '2026-12-18T10:00:00Z',
        'ends_at': '2026-12-19T10:00:00Z',
      });

      expect(restriction.scope, 'commenting');
      expect(restriction.reasonCode, 'harassment');
      expect(restriction.endsAt, isNotNull);
    });

    test('parses appeals returned by the moderation queue', () {
      final appeal = ModerationAppeal.fromMap({
        'appeal_id': 'appeal-1',
        'user_id': 'user-1',
        'restriction_id': 'restriction-1',
        'reason': 'I would like this reviewed.',
        'status': 'open',
        'created_at': '2026-12-18T10:00:00Z',
        'restriction_scope': 'posting',
        'restriction_ends_at': '2026-12-20T10:00:00Z',
      });

      expect(appeal.id, 'appeal-1');
      expect(appeal.userId, 'user-1');
      expect(appeal.restrictionScope, 'posting');
      expect(appeal.restrictionEndsAt, isNotNull);
    });
  });
}
