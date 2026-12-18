Future<void> initialize() async {}

Future<Uri?> prepareForPlayback({
  required String url,
  required String cacheId,
  bool loadWholeSmallReel = true,
}) async => Uri.parse(url);

Future<void> prefetch({
  required String url,
  required String cacheId,
  int cacheSegments = 2,
}) async {}

Future<void> ensureProxyRunning() async {}

Future<void> disposeForTesting() async {}
