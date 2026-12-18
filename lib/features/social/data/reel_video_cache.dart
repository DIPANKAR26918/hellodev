import 'reel_video_cache_stub.dart'
    if (dart.library.io) 'reel_video_cache_io.dart' as platform;

/// RAM-only Reel buffering. Native playback also maintains its own forward
/// buffer; this facade adds a bounded in-memory range cache without disk writes.
abstract final class ReelVideoCache {
  static Future<void> initialize() => platform.initialize();

  /// Small videos are loaded completely; large videos start with two ranges.
  static Future<Uri?> prepareForPlayback({
    required String url,
    required String cacheId,
    bool loadWholeSmallReel = true,
  }) => platform.prepareForPlayback(
    url: url,
    cacheId: cacheId,
    loadWholeSmallReel: loadWholeSmallReel,
  );

  /// Prefetches the opening ranges of the next Reel without blocking playback.
  static Future<void> prefetch({
    required String url,
    required String cacheId,
    int cacheSegments = 2,
  }) => platform.prefetch(
    url: url,
    cacheId: cacheId,
    cacheSegments: cacheSegments,
  );

  static Future<void> ensureProxyRunning() => platform.ensureProxyRunning();

  /// Test-only cleanup; production playback never calls this.
  static Future<void> disposeForTesting() => platform.disposeForTesting();

  /// Partition in-memory media by viewer and media ID.
  static String? cacheId({required String? viewerId, required String mediaId}) {
    final viewer = viewerId?.trim();
    final media = mediaId.trim();
    if (viewer == null || viewer.isEmpty || media.isEmpty) return null;
    return '$viewer-$media';
  }
}
