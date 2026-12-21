import 'package:cross_file/cross_file.dart';

import 'video_duration_reader_stub.dart'
    if (dart.library.io) 'video_duration_reader_io.dart'
    if (dart.library.html) 'video_duration_reader_web.dart' as platform;

Future<double?> readVideoDurationSeconds(XFile file) =>
    platform.readVideoDurationSeconds(file);
