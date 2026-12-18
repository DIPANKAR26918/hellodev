import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/social/data/reel_video_cache.dart';

void main() {
  group('ReelVideoCache cache identity', () {
    test('is stable for the same viewer and media item', () {
      final first = ReelVideoCache.cacheId(
        viewerId: 'viewer-a',
        mediaId: 'media-1',
      );
      final second = ReelVideoCache.cacheId(
        viewerId: 'viewer-a',
        mediaId: 'media-1',
      );
      expect(first, isNotNull);
      expect(first, second);
    });

    test('does not share private media cache keys between viewers', () {
      final first = ReelVideoCache.cacheId(
        viewerId: 'viewer-a',
        mediaId: 'media-1',
      );
      final second = ReelVideoCache.cacheId(
        viewerId: 'viewer-b',
        mediaId: 'media-1',
      );
      expect(first, isNot(second));
    });

    test('requires a viewer and a media ID', () {
      expect(
        ReelVideoCache.cacheId(viewerId: null, mediaId: 'media-1'),
        isNull,
      );
      expect(
        ReelVideoCache.cacheId(viewerId: 'viewer-a', mediaId: ''),
        isNull,
      );
    });
  });

  test('keeps a fully-preloaded small Reel playable from RAM only', () async {
    final sourceBytes = Uint8List.fromList(
      List<int>.generate(1024 * 512, (index) => index % 251),
    );
    final origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    origin.listen((request) async {
      final response = request.response;
      response.headers.set('content-type', 'video/mp4');
      response.headers.set('accept-ranges', 'bytes');
      response.headers.set('content-length', sourceBytes.length.toString());

      if (request.method == 'HEAD') {
        response.statusCode = HttpStatus.ok;
        await response.close();
        return;
      }

      final rangeHeader = request.headers.value('range');
      final match = rangeHeader == null
          ? null
          : RegExp(r'^bytes=(\d+)-(\d*)$').firstMatch(rangeHeader);
      if (match == null) {
        response.statusCode = HttpStatus.ok;
        response.add(sourceBytes);
        await response.close();
        return;
      }

      final start = int.parse(match.group(1)!);
      final end = match.group(2)!.isEmpty
          ? sourceBytes.length - 1
          : int.parse(match.group(2)!);
      final safeEnd = end.clamp(0, sourceBytes.length - 1);
      response.statusCode = HttpStatus.partialContent;
      response.headers.set(
        'content-range',
        'bytes $start-$safeEnd/${sourceBytes.length}',
      );
      response.headers.set(
        'content-length',
        (safeEnd - start + 1).toString(),
      );
      response.add(sourceBytes.sublist(start, safeEnd + 1));
      await response.close();
    });

    await ReelVideoCache.initialize();
    final localUri = await ReelVideoCache.prepareForPlayback(
      url: 'http://127.0.0.1:${origin.port}/reel.mp4',
      cacheId: 'viewer-a-media-ram-test',
    );
    expect(localUri, isNotNull);

    // Stop the origin. The small clip must still be served from the app's RAM.
    await origin.close(force: true);

    final client = HttpClient();
    try {
      final request = await client.getUrl(localUri!);
      request.headers.set('range', 'bytes=100-199');
      final response = await request.close();
      expect(response.statusCode, HttpStatus.partialContent);
      final body = await response.fold<BytesBuilder>(
        BytesBuilder(copy: false),
        (builder, chunk) => builder..add(chunk),
      );
      expect(body.takeBytes(), sourceBytes.sublist(100, 200));
    } finally {
      client.close(force: true);
      await origin.close(force: true);
      await ReelVideoCache.disposeForTesting();
    }
  });
}
