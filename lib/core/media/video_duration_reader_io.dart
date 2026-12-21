import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:video_player/video_player.dart';

Future<double?> readVideoDurationSeconds(XFile file) async {
  VideoPlayerController? controller;
  try {
    controller = VideoPlayerController.file(File(file.path));
    await controller.initialize().timeout(const Duration(seconds: 25));
    final duration = controller.value.duration;
    if (duration <= Duration.zero) return null;
    return duration.inMilliseconds / 1000;
  } catch (_) {
    return null;
  } finally {
    await controller?.dispose();
  }
}
