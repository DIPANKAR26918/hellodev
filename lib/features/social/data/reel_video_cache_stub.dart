Future<void> initialize() async {}
Uri playbackUri(String url) => Uri.parse(url);
Map<String, String> playbackHeaders({required String cacheId}) => const <String, String>{};
Future<void> prefetch({required String url, required String cacheId, int cacheSegments = 2}) async {}
Future<void> ensureProxyRunning() async {}
