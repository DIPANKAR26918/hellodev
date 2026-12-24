import 'package:video_player/video_player.dart';

import 'chat_video_controller_stub.dart'
    if (dart.library.io) 'chat_video_controller_io.dart' as platform;

VideoPlayerController createChatVideoController({
  required String? url,
  required String? localPath,
}) => platform.createChatVideoController(url: url, localPath: localPath);

Future<void> deleteChatVideoFile(String path) =>
    platform.deleteChatVideoFile(path);
