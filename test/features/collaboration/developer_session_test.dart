import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/collaboration/domain/developer_session.dart';

void main() {
  test('parses a pair-programming session', () {
    final session = DeveloperSession.fromMap({
      'id': 'session-1',
      'host_id': 'host-1',
      'host': {
        'username': 'builder',
        'display_name': 'Builder',
        'avatar_url': null,
      },
      'title': 'Debug a Flutter layout',
      'description': 'Work through a responsive layout issue.',
      'session_kind': 'pair_programming',
      'programming_language': 'Dart',
      'status': 'live',
      'code_content': 'void main() {}',
      'code_version': 3,
      'participants': [
        {'user_id': 'host-1'},
        {'user_id': 'guest-1'},
      ],
      'created_at': '2026-12-20T13:00:00Z',
    });

    expect(session.isPairProgramming, isTrue);
    expect(session.isLive, isTrue);
    expect(session.participantCount, 2);
    expect(session.codeVersion, 3);
    expect(session.hostDisplayName, 'Builder');
  });

  test('copyWith changes only live session state', () {
    const session = DeveloperSession(
      id: 'session-1',
      hostId: 'host-1',
      hostUsername: 'builder',
      hostDisplayName: 'Builder',
      hostAvatarUrl: null,
      title: 'Live coding',
      description: '',
      sessionKind: 'live_coding',
      programmingLanguage: 'Dart',
      status: 'live',
      codeContent: 'old',
      codeVersion: 1,
      participantCount: 2,
      createdAt: DateTime.utc(2026, 12, 20),
    );

    final changed = session.copyWith(
      codeContent: 'new',
      codeVersion: 2,
      status: 'ended',
    );

    expect(changed.codeContent, 'new');
    expect(changed.codeVersion, 2);
    expect(changed.status, 'ended');
    expect(changed.title, session.title);
    expect(changed.hostId, session.hostId);
  });
}
