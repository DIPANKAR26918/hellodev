import 'package:flutter/foundation.dart';
import 'package:flutter_video_caching/flutter_video_caching.dart';

bool _initialized = false;

/// Bounded progressive cache: 64 MB RAM, 512 MB disk, 2 MB MP4 ranges.
Future<void> initialize() async {
  try {
    await VideoProxy.init(
      maxMemoryCacheSize: 64,
      maxStorageCacheSize: 512,
      segmentSize: 2,
      maxConcurrentDownloads: 2,
      logPrint: kDebugMode,
    );
    _initialized = true;
  } catch (error) {
    _initialized = false;
    debugPrint('HelloDev Reel cache unavailable; direct playback remains enabled: $error');
  }
}

Uri playbackUri(String url) => _initialized ? url.toLocalUri() : Uri.parse(url);

Map<String, String> playbackHeaders({required String cacheId}) =>
    _initialized ? <String, String>{'CUSTOM-CACHE-ID': cacheId} : const <String, String>{};

/// Queue the next Reel's first two 2 MB ranges without blocking the UI.
Future<void> prefetch({required String url, required String cacheId, int cacheSegments = 2}) async {
  if (!_initialized || cacheSegments <= 0) return;
  try {
    await VideoCaching.precache(
      url,
      headers: <String, Object>{'CUSTOM-CACHE-ID': cacheId},
      cacheSegments: cacheSegments,
      downloadNow: false,
      progressListen: false,
      priority: 0,
    );
  } catch (error) {
    debugPrint('HelloDev next Reel prefetch failed: $error');
  }
}

/// Restart the loopback proxy after the OS tears down background connections.
Future<void> ensureProxyRunning() async {
  if (!_initialized) return;
  try {
    if (!await VideoProxy.isRunning()) await VideoProxy.restart();
  } catch (error) {
    debugPrint('HelloDev Reel cache proxy restart failed: $error');
  }
}
