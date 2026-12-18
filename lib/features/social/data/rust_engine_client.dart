import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/social_models.dart';

/// Raised only when the HTTP client cannot establish/maintain a connection
/// to the Rust service. HTTP error responses and timeouts are kept distinct so
/// write operations are not blindly retried after an ambiguous server response.
class RustEngineUnavailableException implements Exception {
  const RustEngineUnavailableException(this.message);

  final String message;

  @override
  String toString() => 'RustEngineUnavailableException: $message';
}

/// Thin authenticated transport for the Rust social-content engine.
///
/// Flutter keeps presentation and native media playback. The Rust service
/// owns social feed orchestration, ranking, story retrieval and creator search.
class RustEngineClient {
  RustEngineClient(
    this._supabase,
    String baseUrl, {
    http.Client? httpClient,
  }) : _baseUrl = baseUrl.trim().replaceFirst(RegExp(r'/+$'), ''),
       _http = httpClient ?? http.Client();

  final SupabaseClient _supabase;
  final String _baseUrl;
  final http.Client _http;

  Future<List<SocialPost>> fetchPosts({
    String mode = 'latest',
    bool followingOnly = false,
    String? authorId,
    String? format,
    bool popular = false,
    int limit = 30,
  }) async {
    final effectiveMode = followingOnly ? 'following' : mode;
    final payload = await _request(
      'POST',
      '/v1/feed',
      body: {
        'mode': effectiveMode,
        'author_id': authorId,
        'format': format,
        'popular': popular,
        'limit': limit,
      },
    );
    return _items(payload).map(_postFromMap).toList(growable: false);
  }

  Future<List<SocialStory>> fetchStories() async {
    final payload = await _request('GET', '/v1/stories');
    return _items(payload).map(_storyFromMap).toList(growable: false);
  }

  void dispose() => _http.close();

  Future<List<SocialComment>> fetchComments(String postId) async {
    final payload = await _request(
      'GET',
      '/v1/posts/$postId/comments',
    );
    return _items(payload)
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => SocialComment.fromMap(Map<String, dynamic>.from(item)))
        .toList(growable: false);
  }

  Future<void> publishPost({
    required String postType,
    required String format,
    required String caption,
    String? title,
    String? repositoryUrl,
    String? projectUrl,
    required List<String> techStack,
    required List<String> topicSlugs,
    required String visibility,
    required List<Map<String, dynamic>> media,
  }) async {
    await _request(
      'POST',
      '/v1/posts',
      body: {
        'post_type': postType,
        'format': format,
        'caption': caption,
        'title': title,
        'repository_url': repositoryUrl,
        'project_url': projectUrl,
        'tech_stack': techStack,
        'topic_slugs': topicSlugs,
        'visibility': visibility,
        'media': media,
      },
    );
  }

  Future<void> publishStory({
    required String storagePath,
    required String mediaType,
    required String caption,
  }) async {
    await _request(
      'POST',
      '/v1/stories',
      body: {
        'storage_path': storagePath,
        'media_type': mediaType,
        'caption': caption,
      },
    );
  }

  Future<FeedPreferences> fetchFeedPreferences() async {
    final payload = await _request('GET', '/v1/feed/preferences');
    return FeedPreferences(
      defaultFeedMode: _string(
        payload,
        'default_feed_mode',
        fallback: 'recommended',
      ),
      experimentVariant: _string(
        payload,
        'experiment_variant',
        fallback: 'balanced_v1',
      ),
    );
  }

  Future<void> updateDefaultFeedMode(String mode) async {
    await _request(
      'PATCH',
      '/v1/feed/preferences',
      body: {'default_feed_mode': mode},
    );
  }

  Future<void> markNotInterested(String postId) async {
    await _request('POST', '/v1/feed/feedback/$postId', body: const {});
  }

  Future<void> toggleTopicFollow(
    String topicId, {
    required bool currentlyFollowing,
  }) async {
    final uri = Uri.parse('$_baseUrl/v1/topics/$topicId/follow');
    await _requestUri(currentlyFollowing ? 'DELETE' : 'POST', uri);
  }

  Future<String> toggleFollow(String profileId) async {
    final payload = await _request(
      'POST',
      '/v1/profiles/$profileId/follow',
      body: const {},
    );
    return _string(payload, 'state', fallback: 'none');
  }

  Future<void> markStoryViewed(String storyId) async {
    await _request('POST', '/v1/stories/$storyId/view', body: const {});
  }

  Future<void> setPostReaction(
    String postId,
    String reaction, {
    required bool active,
  }) async {
    final uri = Uri.parse('$_baseUrl/v1/posts/$postId/$reaction');
    await _requestUri(active ? 'POST' : 'DELETE', uri);
  }

  Future<void> addComment(String postId, String body) async {
    await _request(
      'POST',
      '/v1/posts/$postId/comments',
      body: {'body': body},
    );
  }

  Future<List<SocialCreator>> searchCreators(String query) async {
    final normalized = query.trim();
    if (normalized.isEmpty) return const [];
    final uri = Uri.parse('$_baseUrl/v1/search/creators')
        .replace(queryParameters: {'q': normalized});
    final payload = await _requestUri('GET', uri);
    return _items(payload).map(_creatorFromMap).toList(growable: false);
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, Object?>? body,
  }) {
    return _requestUri(method, Uri.parse('$_baseUrl$path'), body: body);
  }

  Future<Map<String, dynamic>> _requestUri(
    String method,
    Uri uri, {
    Map<String, Object?>? body,
  }) async {
    final token = _supabase.auth.currentSession?.accessToken;
    if (token == null || token.isEmpty) {
      throw const AuthException('Sign in to use HelloDev social features.');
    }
    if (_baseUrl.isEmpty) {
      throw StateError('HELLODEV_ENGINE_URL is not configured.');
    }

    final headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      if (body != null) 'Content-Type': 'application/json',
    };

    late final http.Response response;
    final requestBody = body == null ? null : jsonEncode(body);
    try {
      response = switch (method) {
        'POST' => await _http
            .post(uri, headers: headers, body: requestBody)
            .timeout(const Duration(seconds: 25)),
        'DELETE' => await _http
            .delete(uri, headers: headers)
            .timeout(const Duration(seconds: 25)),
        'PATCH' => await _http
            .patch(uri, headers: headers, body: requestBody)
            .timeout(const Duration(seconds: 25)),
        _ => await _http
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 25)),
      };
    } on TimeoutException {
      // A timed-out write may already have reached the server. Do not
      // downgrade it to a connection failure or automatically repeat it.
      rethrow;
    } on http.ClientException catch (error) {
      throw RustEngineUnavailableException(error.message);
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw StateError(
        'HelloDev Rust Engine returned an invalid response '
        '(${response.statusCode}).',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map
          ? decoded['message']?.toString()
          : null;
      throw StateError(
        message ?? 'HelloDev Engine request failed (${response.statusCode}).',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid HelloDev Engine response.');
    }
    return decoded;
  }

  List<dynamic> _items(Map<String, dynamic> payload) {
    final value = payload['items'];
    if (value is! List) {
      throw const FormatException('HelloDev Engine response has no items.');
    }
    return value;
  }

  SocialPost _postFromMap(dynamic value) {
    if (value is! Map) {
      throw const FormatException('Invalid post returned by HelloDev Engine.');
    }
    final map = Map<String, dynamic>.from(value);
    final List<dynamic> mediaRows = map['media'] is List
        ? map['media'] as List<dynamic>
        : const <dynamic>[];
    final media = <SocialMediaItem>[];
    for (final item in mediaRows) {
      if (item is! Map) continue;
      final mediaMap = Map<String, dynamic>.from(item);
      final url = mediaMap['url'];
      if (url is! String || url.isEmpty) continue;
      media.add(
        SocialMediaItem.fromMap(
          mediaMap,
          url: url,
          thumbnailUrl: mediaMap['thumbnail_url'] as String?,
        ),
      );
    }

    return SocialPost(
      id: _string(map, 'id'),
      authorId: _string(map, 'author_id'),
      authorUsername: _string(map, 'author_username', fallback: 'developer'),
      authorDisplayName: _string(
        map,
        'author_display_name',
        fallback: 'Developer',
      ),
      authorAvatarUrl: map['author_avatar_url'] as String?,
      format: map['format'] == 'reel'
          ? SocialPostFormat.reel
          : SocialPostFormat.post,
      postType: _string(map, 'post_type', fallback: 'project_showcase'),
      title: map['title'] as String?,
      caption: _string(map, 'caption'),
      media: media,
      likesCount: _integer(map, 'likes_count'),
      commentsCount: _integer(map, 'comments_count'),
      repostsCount: _integer(map, 'reposts_count'),
      viewsCount: _integer(map, 'views_count'),
      isLiked: map['is_liked'] == true,
      isSaved: map['is_saved'] == true,
      isReposted: map['is_reposted'] == true,
      isFollowing: map['is_following'] == true,
      createdAt: _date(map['created_at']),
      repositoryUrl: map['repository_url'] as String?,
      projectUrl: map['project_url'] as String?,
      techStack: _strings(map['tech_stack']),
      topics: _strings(map['topics']),
      topicSlugs: _strings(map['topic_slugs']),
    );
  }

  SocialStory _storyFromMap(dynamic value) {
    if (value is! Map) {
      throw const FormatException('Invalid Story returned by HelloDev Engine.');
    }
    final map = Map<String, dynamic>.from(value);
    return SocialStory(
      id: _string(map, 'id'),
      authorId: _string(map, 'author_id'),
      authorUsername: _string(map, 'author_username', fallback: 'developer'),
      authorDisplayName: _string(
        map,
        'author_display_name',
        fallback: 'Developer',
      ),
      authorAvatarUrl: map['author_avatar_url'] as String?,
      mediaType: map['media_type'] == 'video'
          ? SocialMediaType.video
          : SocialMediaType.image,
      mediaUrl: _string(map, 'media_url'),
      caption: _string(map, 'caption'),
      createdAt: _date(map['created_at']),
      expiresAt: _date(map['expires_at']),
      isViewed: map['is_viewed'] == true,
    );
  }

  SocialCreator _creatorFromMap(dynamic value) {
    if (value is! Map) {
      throw const FormatException(
        'Invalid creator returned by HelloDev Engine.',
      );
    }
    final map = Map<String, dynamic>.from(value);
    return SocialCreator.fromMap(
      map,
      isFollowing: map['is_following'] == true,
    );
  }

  String _string(
    Map<String, dynamic> map,
    String key, {
    String fallback = '',
  }) {
    final value = map[key];
    return value is String ? value : fallback;
  }

  int _integer(Map<String, dynamic> map, String key) {
    final value = map[key];
    return value is num ? value.toInt() : 0;
  }

  List<String> _strings(dynamic value) {
    if (value is! List) return const [];
    return value.whereType<String>().toList(growable: false);
  }

  DateTime _date(dynamic value) {
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed.toLocal();
    }
    return DateTime.now();
  }
}
