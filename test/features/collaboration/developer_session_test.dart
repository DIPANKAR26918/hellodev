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
    final session = DeveloperSession(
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
  test('parses Live Studio topics and developer identities', () {
    final session = DeveloperSession.fromMap({
      'id': 'session-2',
      'host_id': 'host-1',
      'host': {
        'username': 'hostdev',
        'display_name': 'Host Dev',
        'avatar_url': 'https://example.com/host.png',
      },
      'title': 'Build a Flutter app',
      'description': 'Pair on a feature.',
      'session_kind': 'pair_programming',
      'programming_language': 'Dart',
      'topic': 'Mobile development',
      'status': 'live',
      'code_content': '',
      'code_version': 0,
      'participants': [
        {
          'user_id': 'host-1',
          'role': 'host',
          'profile': {
            'username': 'hostdev',
            'display_name': 'Host Dev',
            'avatar_url': 'https://example.com/host.png',
          },
        },
        {
          'user_id': 'guest-1',
          'role': 'participant',
          'profile': {
            'username': 'guestdev',
            'display_name': 'Guest Dev',
            'avatar_url': 'https://example.com/guest.png',
          },
        },
      ],
      'created_at': '2026-12-20T13:00:00Z',
    });

    expect(session.topic, 'Mobile development');
    expect(session.participantCount, 2);
    expect(session.participants.last.displayName, 'Guest Dev');
    expect(session.participants.last.avatarUrl, 'https://example.com/guest.png');

    expect(session.topic, 'Mobile development');
  });



  test('parses secure LiveKit room credentials', () {
    final credentials = LiveRoomCredentials.fromMap({
      'serverUrl': 'wss://hello.livekit.cloud',
      'token': 'signed-room-token',
      'identity': 'user-device',
      'isHost': true,
    });

    expect(credentials.serverUrl, 'wss://hello.livekit.cloud');
    expect(credentials.token, 'signed-room-token');
    expect(credentials.identity, 'user-device');
    expect(credentials.isHost, isTrue);
  });

  test('rejects incomplete LiveKit room credentials', () {
    expect(
      () => LiveRoomCredentials.fromMap({
        'serverUrl': 'wss://hello.livekit.cloud',
        'token': '',
        'identity': 'user-device',
      }),
      throwsFormatException,
    );
  });

  test('parses public live broadcast credentials', () {
    final credentials = LiveBroadcastCredentials.fromMap({
      'egressId': 'egress-123',
      'playbackUrl': 'https://example.com/live/index.m3u8',
      'broadcastStatus': 'live',
      'alreadyRunning': true,
    });

    expect(credentials.egressId, 'egress-123');
    expect(credentials.playbackUrl, 'https://example.com/live/index.m3u8');
    expect(credentials.broadcastStatus, 'live');
    expect(credentials.alreadyRunning, isTrue);
  });

  test('rejects incomplete live broadcast credentials', () {
    expect(
      () => LiveBroadcastCredentials.fromMap({
        'egressId': '',
        'playbackUrl': '',
      }),
      throwsFormatException,
    );
  });
  test('counts only fresh non-host participants as live viewers', () {
    final now = DateTime.now().toUtc();
    final session = DeveloperSession.fromMap({
      'id': 'session-viewers',
      'host_id': 'host-1',
      'host': {'username': 'host', 'display_name': 'Host'},
      'title': 'Live architecture review',
      'description': '',
      'session_kind': 'live_coding',
      'programming_language': 'Dart',
      'status': 'live',
      'code_content': '',
      'code_version': 0,
      'created_at': now.toIso8601String(),
      'participants': [
        {
          'user_id': 'host-1',
          'role': 'host',
          'last_seen_at': now.toIso8601String(),
        },
        {
          'user_id': 'viewer-1',
          'role': 'participant',
          'last_seen_at': now.subtract(const Duration(seconds: 20)).toIso8601String(),
        },
        {
          'user_id': 'viewer-2',
          'role': 'participant',
          'last_seen_at': now.subtract(const Duration(minutes: 3)).toIso8601String(),
        },
      ],
    });

    expect(
      session.activeParticipants.map((p) => p.userId).toList(),
      ['host-1', 'viewer-1'],
    );
    expect(session.liveViewerCount, 1);
  });

}
