import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/social/data/reel_video_cache.dart';

void main() {
  group('ReelVideoCache cache identity', () {
    test('is stable for the same viewer and media item', () {
      final first = ReelVideoCache.cacheId(viewerId: 'viewer-a', mediaId: 'media-1');
      final second = ReelVideoCache.cacheId(viewerId: 'viewer-a', mediaId: 'media-1');
      expect(first, isNotNull);
      expect(first, second);
    });

    test('does not share private media cache keys between viewers', () {
      final first = ReelVideoCache.cacheId(viewerId: 'viewer-a', mediaId: 'media-1');
      final second = ReelVideoCache.cacheId(viewerId: 'viewer-b', mediaId: 'media-1');
      expect(first, isNot(second));
    });

    test('requires a viewer and a media ID', () {
      expect(ReelVideoCache.cacheId(viewerId: null, mediaId: 'media-1'), isNull);
      expect(ReelVideoCache.cacheId(viewerId: 'viewer-a', mediaId: ''), isNull);
    });
  });
}
