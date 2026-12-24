import 'package:video_player/video_player.dart';

import 'chat_video_controller_stub.dart'
    if (dart.library.io) 'chat_video_controller_io.dart' as platform;

VideoPlayerController createChatVideoController({
  required String? url,
  required String? localPath,
}) => platform.createChatVideoController(url: url, localPath: localPath);

Future<void> deleteChatVideoFile(String path) =>
    platform.deleteChatVideoFile(path);

/// Writes an ephemeral decrypted video into the app-private temp directory.
Future<String> writeDecryptedChatVideoFile({
  required String messageId,
  required String extension,
  required List<int> bytes,
}) => platform.writeDecryptedChatVideoFile(
  messageId: messageId,
  extension: extension,
  bytes: bytes,
);

/// Removes decrypted video files left behind by a previous app process.
Future<void> clearTemporaryDecryptedVideoFiles() =>
    platform.clearTemporaryDecryptedVideoFiles();
