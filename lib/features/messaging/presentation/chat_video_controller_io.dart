import 'dart:io';

import 'package:video_player/video_player.dart';

VideoPlayerController createChatVideoController({
  required String? url,
  required String? localPath,
}) {
  if (localPath != null) {
    return VideoPlayerController.file(File(localPath));
  }
  if (url != null) {
    return VideoPlayerController.networkUrl(Uri.parse(url));
  }
  throw ArgumentError('A local path or video URL is required.');
}

Future<void> deleteChatVideoFile(String path) async {
  try {
    final file = File(path);
    if (await file.exists()) await file.delete();
  } catch (_) {
    // Temporary plaintext media cleanup is best-effort.
  }
}
