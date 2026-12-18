import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

const int _segmentSizeBytes = 2 * 1024 * 1024;
const int _maxMemoryCacheBytes = 64 * 1024 * 1024;
const int _smallReelMemoryThresholdBytes = 12 * 1024 * 1024;
const int _maxConcurrentPrefetches = 2;

class _ReelMedia {
  _ReelMedia({required this.cacheId, required this.source});

  final String cacheId;
  Uri source;
  int? contentLength;
  String contentType = 'video/mp4';
  Future<void>? metadataTask;
}

class _ByteRange {
  const _ByteRange(this.start, this.end);

  final int start;
  final int end;
}

final HttpClient _httpClient = HttpClient()
  ..connectionTimeout = const Duration(seconds: 15);
final Map<String, _ReelMedia> _mediaById = <String, _ReelMedia>{};
final Map<String, Future<Uint8List>> _pendingChunks =
    <String, Future<Uint8List>>{};
final LinkedHashMap<String, Uint8List> _memoryChunks =
    LinkedHashMap<String, Uint8List>();
HttpServer? _server;
int _memoryBytes = 0;

/// Starts a loopback-only HTTP range proxy. Segment bytes exist only in RAM;
/// closing the app clears the cache because nothing is written to disk.
Future<void> initialize() => ensureProxyRunning();

Future<void> ensureProxyRunning() async {
  if (_server != null) return;

  try {
    final server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
      shared: true,
    );
    _server = server;
    server.listen(
      _handleRequest,
      onError: (Object error) {
        debugPrint('HelloDev Reel RAM proxy listener error: $error');
      },
    );
  } catch (error) {
    _server = null;
    debugPrint('HelloDev Reel RAM proxy unavailable: $error');
  }
}

/// Registers the media, warms the first ranges, then returns its local URI.
/// Clips up to 12 MB are loaded completely before playback starts.
Future<Uri?> prepareForPlayback({
  required String url,
  required String cacheId,
  bool loadWholeSmallReel = true,
}) async {
  await ensureProxyRunning();
  final server = _server;
  if (server == null || cacheId.isEmpty || url.isEmpty) return null;

  final media = _registerMedia(url: url, cacheId: cacheId);
  try {
    await _ensureMetadata(media);
    final length = media.contentLength!;
    final totalChunks = _chunkCount(length);
    final chunksToLoad = loadWholeSmallReel &&
            length <= _smallReelMemoryThresholdBytes
        ? totalChunks
        : math.min(2, totalChunks).toInt();
    await _warmSegments(media, chunksToLoad);
    return _localUri(server.port, cacheId);
  } catch (error) {
    debugPrint('HelloDev Reel RAM preparation failed: $error');
    return null;
  }
}

/// Prefetches the next Reel's opening byte ranges directly into RAM.
Future<void> prefetch({
  required String url,
  required String cacheId,
  int cacheSegments = 2,
}) async {
  if (cacheSegments <= 0 || cacheId.isEmpty || url.isEmpty) return;
  await ensureProxyRunning();
  if (_server == null) return;

  final media = _registerMedia(url: url, cacheId: cacheId);
  try {
    await _ensureMetadata(media);
    await _warmSegments(
      media,
      math.min(cacheSegments, _chunkCount(media.contentLength!)).toInt(),
    );
  } catch (error) {
    debugPrint('HelloDev next Reel RAM prefetch failed: $error');
  }
}

_ReelMedia _registerMedia({required String url, required String cacheId}) {
  final source = Uri.parse(url);
  final existing = _mediaById[cacheId];
  if (existing != null) {
    // Supabase signed URLs can rotate while the media ID remains stable.
    if (existing.source != source) {
      existing.source = source;
      existing.contentLength = null;
      existing.metadataTask = null;
    }
    return existing;
  }

  final media = _ReelMedia(cacheId: cacheId, source: source);
  _mediaById[cacheId] = media;
  return media;
}

Uri _localUri(int port, String cacheId) => Uri(
  scheme: 'http',
  host: InternetAddress.loopbackIPv4.address,
  port: port,
  pathSegments: <String>['reel', cacheId],
);

int _chunkCount(int length) =>
    length <= 0 ? 0 : (length + _segmentSizeBytes - 1) ~/ _segmentSizeBytes;

String _chunkKey(_ReelMedia media, int index) => '${media.cacheId}:$index';

Future<void> _ensureMetadata(_ReelMedia media) async {
  if (media.contentLength != null) return;
  final pending = media.metadataTask;
  if (pending != null) return pending;

  final task = _loadMetadata(media);
  media.metadataTask = task;
  try {
    await task;
  } finally {
    if (identical(media.metadataTask, task)) {
      media.metadataTask = null;
    }
  }
}

Future<void> _loadMetadata(_ReelMedia media) async {
  final request = await _httpClient.headUrl(media.source);
  request.followRedirects = true;
  request.headers.set('accept-encoding', 'identity');
  final response = await request.close();
  final length = response.contentLength;
  final contentType = response.headers.contentType?.mimeType;
  final statusCode = response.statusCode;
  await response.drain<void>();

  if (statusCode < HttpStatus.ok ||
      statusCode >= HttpStatus.multipleChoices ||
      length <= 0) {
    throw HttpException(
      'Video metadata request failed (HTTP $statusCode).',
      uri: media.source,
    );
  }

  media.contentLength = length;
  media.contentType = contentType ?? 'video/mp4';
}

Future<void> _warmSegments(_ReelMedia media, int count) async {
  if (count <= 0) return;
  var nextIndex = 0;
  final workerCount = math.min(_maxConcurrentPrefetches, count).toInt();
  final workers = List<Future<void>>.generate(workerCount, (_) async {
    while (true) {
      final index = nextIndex++;
      if (index >= count) return;
      await _getChunk(media, index);
    }
  });
  await Future.wait(workers);
}

Future<Uint8List> _getChunk(_ReelMedia media, int index) async {
  final key = _chunkKey(media, index);
  final cached = _getMemoryChunk(key);
  if (cached != null) return cached;

  final pending = _pendingChunks[key];
  if (pending != null) return pending;

  late final Future<Uint8List> task;
  task = _downloadChunk(media, index);
  _pendingChunks[key] = task;
  try {
    return await task;
  } finally {
    if (identical(_pendingChunks[key], task)) {
      _pendingChunks.remove(key);
    }
  }
}

Future<Uint8List> _downloadChunk(_ReelMedia media, int index) async {
  await _ensureMetadata(media);
  final length = media.contentLength!;
  final start = index * _segmentSizeBytes;
  if (start >= length) return Uint8List(0);
  final end = math.min(length - 1, start + _segmentSizeBytes - 1).toInt();

  final request = await _httpClient.getUrl(media.source);
  request.followRedirects = true;
  request.headers
    ..set('accept-encoding', 'identity')
    ..set('range', 'bytes=$start-$end');
  final response = await request.close();

  if (response.statusCode == HttpStatus.partialContent) {
    final rangeStart = _contentRangeStart(response.headers.value('content-range'));
    final rangeLength = _contentRangeTotal(response.headers.value('content-range'));
    if (rangeLength != null && rangeLength > 0) {
      media.contentLength = rangeLength;
    }
    final responseType = response.headers.contentType?.mimeType;
    if (responseType != null) media.contentType = responseType;

    final bytes = await _readResponseBytes(
      response,
      maximumBytes: _segmentSizeBytes,
    );
    final expectedLength = end - start + 1;
    if (bytes.isEmpty ||
        bytes.length != expectedLength ||
        (rangeStart != null && rangeStart != start)) {
      throw HttpException('The video server returned an unexpected byte range.');
    }
    _putMemoryChunk(_chunkKey(media, index), bytes);
    return bytes;
  }

  if (response.statusCode == HttpStatus.ok) {
    final responseLength = response.contentLength;
    if (responseLength > 0 && responseLength <= _maxMemoryCacheBytes) {
      final wholeFile = await _readResponseBytes(
        response,
        maximumBytes: _maxMemoryCacheBytes,
      );
      media.contentLength = wholeFile.length;
      final responseType = response.headers.contentType?.mimeType;
      if (responseType != null) media.contentType = responseType;
      _cacheWholeFile(media, wholeFile);
      final cached = _getMemoryChunk(_chunkKey(media, index));
      if (cached != null) return cached;
    } else {
      await response.listen((_) {}).cancel();
    }
    throw HttpException(
      'The video server does not support byte-range loading.',
      uri: media.source,
    );
  }

  final statusCode = response.statusCode;
  await response.drain<void>();
  throw HttpException(
    'Video range request failed (HTTP $statusCode).',
    uri: media.source,
  );
}

Future<Uint8List> _readResponseBytes(
  HttpClientResponse response, {
  required int maximumBytes,
}) async {
  final builder = BytesBuilder(copy: false);
  await for (final chunk in response) {
    if (builder.length + chunk.length > maximumBytes) {
      throw HttpException('Video range exceeded the in-memory segment limit.');
    }
    builder.add(chunk);
  }
  return builder.takeBytes();
}

void _cacheWholeFile(_ReelMedia media, Uint8List bytes) {
  for (var offset = 0, index = 0;
      offset < bytes.length;
      offset += _segmentSizeBytes, index++) {
    final end = math.min(bytes.length, offset + _segmentSizeBytes).toInt();
    _putMemoryChunk(
      _chunkKey(media, index),
      Uint8List.fromList(bytes.sublist(offset, end)),
    );
  }
}

Uint8List? _getMemoryChunk(String key) {
  final value = _memoryChunks.remove(key);
  if (value == null) return null;
  _memoryChunks[key] = value;
  return value;
}

void _putMemoryChunk(String key, Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > _maxMemoryCacheBytes) return;
  final previous = _memoryChunks.remove(key);
  if (previous != null) _memoryBytes -= previous.length;

  _memoryChunks[key] = bytes;
  _memoryBytes += bytes.length;
  while (_memoryBytes > _maxMemoryCacheBytes && _memoryChunks.isNotEmpty) {
    final oldestKey = _memoryChunks.keys.first;
    final oldest = _memoryChunks.remove(oldestKey)!;
    _memoryBytes -= oldest.length;
  }
}

Future<Uint8List> _readRange(
  _ReelMedia media,
  int start,
  int end,
) async {
  final firstChunk = start ~/ _segmentSizeBytes;
  final lastChunk = end ~/ _segmentSizeBytes;
  final builder = BytesBuilder(copy: false);

  for (var index = firstChunk; index <= lastChunk; index++) {
    final chunk = await _getChunk(media, index);
    final chunkStart = index * _segmentSizeBytes;
    final from = math.max(0, start - chunkStart).toInt();
    final to = math.min(chunk.length, end - chunkStart + 1).toInt();
    if (from < to) {
      builder.add(Uint8List.sublistView(chunk, from, to));
    }
  }

  final bytes = builder.takeBytes();
  if (bytes.length != end - start + 1) {
    throw HttpException('The requested video range is not fully available in RAM.');
  }
  return bytes;
}

Uint8List? _readWholeFileFromMemory(_ReelMedia media) {
  final length = media.contentLength;
  if (length == null || length <= 0 || length > _smallReelMemoryThresholdBytes) {
    return null;
  }

  final builder = BytesBuilder(copy: false);
  final chunks = _chunkCount(length);
  for (var index = 0; index < chunks; index++) {
    final bytes = _getMemoryChunk(_chunkKey(media, index));
    if (bytes == null) return null;
    builder.add(bytes);
  }
  return builder.takeBytes();
}

Future<void> _handleRequest(HttpRequest request) async {
  final segments = request.uri.pathSegments;
  if (segments.length != 2 || segments.first != 'reel') {
    request.response.statusCode = HttpStatus.notFound;
    await request.response.close();
    return;
  }

  final media = _mediaById[segments[1]];
  if (media == null) {
    request.response.statusCode = HttpStatus.notFound;
    await request.response.close();
    return;
  }

  final response = request.response;
  response.headers
    ..set('cache-control', 'no-store, no-cache, must-revalidate')
    ..set('accept-ranges', 'bytes');

  var responseCommitted = false;
  try {
    await _ensureMetadata(media);
    response.headers.set('content-type', media.contentType);

    if (request.method == 'HEAD') {
      response.statusCode = HttpStatus.ok;
      response.headers.set('content-length', media.contentLength.toString());
      responseCommitted = true;
      await response.close();
      return;
    }

    if (request.method != 'GET') {
      response.statusCode = HttpStatus.methodNotAllowed;
      responseCommitted = true;
      await response.close();
      return;
    }

    final rangeHeader = request.headers.value('range');
    if (rangeHeader == null) {
      final wholeFile = _readWholeFileFromMemory(media);
      if (wholeFile != null) {
        response.statusCode = HttpStatus.ok;
        response.headers.set('content-length', wholeFile.length.toString());
        responseCommitted = true;
        response.add(wholeFile);
        await response.close();
        return;
      }

      final upstreamRequest = await _httpClient.getUrl(media.source);
      upstreamRequest.followRedirects = true;
      upstreamRequest.headers.set('accept-encoding', 'identity');
      final upstream = await upstreamRequest.close();
      response.statusCode = upstream.statusCode;
      _copyResponseHeaders(upstream.headers, response.headers);
      responseCommitted = true;
      await upstream.pipe(response);
      return;
    }

    final totalLength = media.contentLength!;
    final range = _parseByteRange(rangeHeader, totalLength);
    if (range == null) {
      response.statusCode = HttpStatus.rangeNotSatisfiable;
      response.headers.set('content-range', 'bytes */$totalLength');
      response.headers.set('content-length', '0');
      responseCommitted = true;
      await response.close();
      return;
    }

    final bytes = await _readRange(media, range.start, range.end);
    response.statusCode = HttpStatus.partialContent;
    response.headers
      ..set('content-length', bytes.length.toString())
      ..set('content-range', 'bytes ${range.start}-${range.end}/$totalLength');
    responseCommitted = true;
    response.add(bytes);
    await response.close();
  } catch (error) {
    debugPrint('HelloDev Reel RAM proxy request failed: $error');
    if (!responseCommitted) {
      response.statusCode = HttpStatus.badGateway;
      response.headers.set('content-type', 'text/plain; charset=utf-8');
      response.write('Reel data is temporarily unavailable.');
    }
    try {
      await response.close();
    } catch (_) {
      // The player may already have closed the connection.
    }
  }
}

void _copyResponseHeaders(HttpHeaders from, HttpHeaders to) {
  for (final name in <String>[
    'content-type',
    'content-length',
    'content-range',
    'accept-ranges',
    'last-modified',
  ]) {
    final value = from.value(name);
    if (value != null) to.set(name, value);
  }
}

_ByteRange? _parseByteRange(String value, int length) {
  final match = RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(value.trim());
  if (match == null || length <= 0) return null;

  final startText = match.group(1)!;
  final endText = match.group(2)!;
  if (startText.isEmpty && endText.isEmpty) return null;

  late final int start;
  late final int end;
  if (startText.isEmpty) {
    final suffixLength = int.tryParse(endText);
    if (suffixLength == null || suffixLength <= 0) return null;
    start = math.max(0, length - suffixLength).toInt();
    end = length - 1;
  } else {
    start = int.tryParse(startText) ?? length;
    end = endText.isEmpty
        ? length - 1
        : math.min(int.tryParse(endText) ?? -1, length - 1).toInt();
  }

  if (start < 0 || start >= length || end < start) return null;
  return _ByteRange(start, end);
}

int? _contentRangeStart(String? header) {
  if (header == null) return null;
  final match = RegExp(r'^bytes\s+(\d+)-\d+/(?:\d+|\*)$').firstMatch(header);
  return match == null ? null : int.tryParse(match.group(1)!);
}

int? _contentRangeTotal(String? header) {
  if (header == null) return null;
  final match = RegExp(r'^bytes\s+\d+-\d+/(\d+)$').firstMatch(header);
  return match == null ? null : int.tryParse(match.group(1)!);
}


/// Test-only cleanup. Production playback keeps the loopback server alive.
Future<void> disposeForTesting() async {
  final server = _server;
  _server = null;
  if (server != null) await server.close(force: true);
  _mediaById.clear();
  _pendingChunks.clear();
  _memoryChunks.clear();
  _memoryBytes = 0;
}
