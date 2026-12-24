import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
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

Future<String> writeDecryptedChatVideoFile({
  required String messageId,
  required String extension,
  required List<int> bytes,
}) async {
  final directory = await getTemporaryDirectory();
  final file = File(
    p.join(
      directory.path,
      'hellodev_e2ee_${messageId}_${DateTime.now().microsecondsSinceEpoch}.$extension',
    ),
  );
  final buffer = Uint8List.fromList(bytes);
  try {
    await file.writeAsBytes(buffer, flush: true);
    return file.path;
  } finally {
    buffer.fillRange(0, buffer.length, 0);
  }
}

Future<void> clearTemporaryDecryptedVideoFiles() async {
  try {
    final directory = await getTemporaryDirectory();
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is File &&
          p.basename(entity.path).startsWith('hellodev_e2ee_')) {
        await entity.delete();
      }
    }
  } catch (_) {
    // Cleanup is best-effort if the OS has already removed the temp directory.
  }
}
