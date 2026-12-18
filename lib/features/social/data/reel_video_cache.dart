import 'reel_video_cache_stub.dart'
    if (dart.library.io) 'reel_video_cache_io.dart' as platform;

/// Cross-platform entry point for the native Reel segment cache.
abstract final class ReelVideoCache {
  static Future<void> initialize() => platform.initialize();
  static Uri playbackUri(String url) => platform.playbackUri(url);
  static Map<String, String> playbackHeaders({required String cacheId}) =>
      platform.playbackHeaders(cacheId: cacheId);
  static Future<void> prefetch({
    required String url,
    required String cacheId,
    int cacheSegments = 2,
  }) => platform.prefetch(url: url, cacheId: cacheId, cacheSegments: cacheSegments);
  static Future<void> ensureProxyRunning() => platform.ensureProxyRunning();

  /// Partition local media cache by viewer and storage media ID.
  static String? cacheId({required String? viewerId, required String mediaId}) {
    final viewer = viewerId?.trim();
    if (viewer == null || viewer.isEmpty || mediaId.trim().isEmpty) return null;
    return '$viewer-$mediaId';
  }
}
