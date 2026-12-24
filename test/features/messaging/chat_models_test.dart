import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/messaging/domain/chat_models.dart';

void main() {
  group('ChatMessage encryption metadata', () {
    test('marks ciphertext-backed messages as encrypted', () {
      final message = ChatMessage.fromMap({
        'id': 'message-1',
        'conversation_id': 'conversation-1',
        'sender_id': 'sender-1',
        'body': '',
        'message_type': 'encrypted',
        'is_encrypted': true,
        'created_at': '2026-12-24T10:00:00.000Z',
        'deleted_at': null,
        'sender': {
          'username': 'builder',
          'display_name': 'Builder',
          'avatar_url': null,
        },
      });

      expect(message.isEncrypted, isTrue);
      expect(message.body, isEmpty);
      expect(message.messageType, 'encrypted');
    });

    test('keeps historical plaintext messages unencrypted by default', () {
      final message = ChatMessage.fromMap({
        'id': 'message-2',
        'conversation_id': 'conversation-1',
        'sender_id': 'sender-1',
        'body': 'Hello',
        'message_type': 'text',
        'created_at': '2026-12-24T10:00:00.000Z',
        'deleted_at': null,
        'sender': {
          'username': 'builder',
          'display_name': 'Builder',
          'avatar_url': null,
        },
      });

      expect(message.isEncrypted, isFalse);
      expect(message.body, 'Hello');
    });
  });
}
