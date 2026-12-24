import 'package:video_player/video_player.dart';

VideoPlayerController createChatVideoController({
  required String? url,
  required String? localPath,
}) {
  if (url != null) {
    return VideoPlayerController.networkUrl(Uri.parse(url));
  }
  throw UnsupportedError('Local decrypted video playback is not available.');
}

Future<void> deleteChatVideoFile(String path) async {}

Future<String> writeDecryptedChatVideoFile({
  required String messageId,
  required String extension,
  required List<int> bytes,
}) async =>
    throw UnsupportedError('Local decrypted video playback is not available.');

Future<void> clearTemporaryDecryptedVideoFiles() async {}
