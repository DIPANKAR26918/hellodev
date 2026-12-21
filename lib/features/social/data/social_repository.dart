import 'dart:async';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tusc/tusc.dart';

import '../../../core/config/app_config.dart';
import '../../create/domain/creator_tools_models.dart';
import '../domain/feed_ranker.dart';
import '../domain/social_models.dart';

class SocialRepository {
  SocialRepository(this._client);

  static const mediaBucket = 'hellodev-media';
  static const maxPostMedia = 10;
  static const maxMediaBytes = 100 * 1024 * 1024;
  static const tusChunkSize = 6 * 1024 * 1024;
  static const _signedUrlLifetimeSeconds = 3600;

  final SupabaseClient _client;

  String? get currentUserId => _client.auth.currentUser?.id;
  String? get _userId => currentUserId;

  Future<List<SocialPost>> fetchPosts({
    bool followingOnly = false,
    String? authorId,
    String? format,
    bool popular = false,
    bool includeLongVideos = false,
    int limit = 30,
    int offset = 0,
  }) async {
    final userId = _userId;
    if (userId == null) return const [];

    var followedIds = const <String>[];
    final followingIdsFuture = _fetchFollowingIds(userId);
    if (followingOnly) {
      // The following graph is required for this query, but normal discovery
      // feeds can fetch it in parallel with their posts.
      followedIds = await followingIdsFuture;
      if (followedIds.isEmpty) return const [];
    }
    if (limit <= 0 || offset < 0) {
      throw ArgumentError('Feed limit must be positive and offset non-negative.');
    }
    final queryLimit = format == 'reel' || includeLongVideos
        ? limit
        : (limit * 3 > 100 ? 100 : limit * 3);
    const selectColumns =
        'id, author_id, post_type, post_format, visibility, title, body, '
        'repository_url, project_url, tech_stack, '
        'likes_count, comments_count, comments_enabled, reposts_count, views_count, created_at, '
        'author:profiles!posts_author_id_fkey('
        'id, username, display_name, avatar_url), '
        'media:post_media('
        'id, storage_path, media_type, thumbnail_path, width, height, '
        'duration_seconds, sort_order, alt_text, transcript, caption_tracks), '
        'topics:post_topic_tags(topic:creator_topics(slug, label))';

    final authors = followingOnly ? followedIds : const <String>[];
    final List<Map<String, dynamic>> rows;

    if (includeLongVideos) {
      // The Reels surface intentionally mixes short vertical reels and
      // long-form videos; each post keeps its own declared format.
      rows = await _client
          .from('posts')
          .select(selectColumns)
          .inFilter('post_format', ['reel', 'video'])
          .neq('author_id', userId)
          .order(popular ? 'likes_count' : 'created_at', ascending: false)
          .order('created_at', ascending: false)
          .order('id', ascending: true)
          .range(offset, offset + queryLimit - 1);
    } else if (authorId != null && format != null) {
      rows = await _client
          .from('posts')
          .select(selectColumns)
          .eq('author_id', authorId)
          .eq('post_format', format)
          .order('created_at', ascending: false)
          .order('id', ascending: true)
          .range(offset, offset + queryLimit - 1);
    } else if (authorId != null) {
      rows = await _client
          .from('posts')
          .select(selectColumns)
          .eq('author_id', authorId)
          .order('created_at', ascending: false)
          .order('id', ascending: true)
          .range(offset, offset + queryLimit - 1);
    } else if (format != null && followingOnly) {
      rows = await _client
          .from('posts')
          .select(selectColumns)
          .eq('post_format', format)
          .inFilter('author_id', authors)
          .order(popular ? 'likes_count' : 'created_at', ascending: false)
          .order('created_at', ascending: false)
          .order('id', ascending: true)
          .range(offset, offset + queryLimit - 1);
    } else if (format != null) {
      rows = await _client
          .from('posts')
          .select(selectColumns)
          .eq('post_format', format)
          .neq('author_id', userId)
          .order(popular ? 'likes_count' : 'created_at', ascending: false)
          .order('created_at', ascending: false)
          .order('id', ascending: true)
          .range(offset, offset + queryLimit - 1);
    } else if (followingOnly) {
      rows = await _client
          .from('posts')
          .select(selectColumns)
          .inFilter('author_id', authors)
          .order(popular ? 'likes_count' : 'created_at', ascending: false)
          .order('created_at', ascending: false)
          .order('id', ascending: true)
          .range(offset, offset + queryLimit - 1);
    } else {
      rows = await _client
          .from('posts')
          .select(selectColumns)
          .neq('author_id', userId)
          .order(popular ? 'likes_count' : 'created_at', ascending: false)
          .order('created_at', ascending: false)
          .order('id', ascending: true)
          .range(offset, offset + queryLimit - 1);
    }

    if (!followingOnly) {
      try {
        followedIds = await followingIdsFuture;
      } catch (error) {
        debugPrint('Could not load follow hints for the feed: $error');
      }
    }
    if (rows.isEmpty) return const [];

    final candidatePostIds = rows
        .map((row) => row['id'] as String)
        .toList(growable: false);
    Set<String> hiddenPostIds;
    try {
      final hiddenRows = await _client
          .from('user_post_feedback')
          .select('post_id')
          .eq('user_id', userId)
          .inFilter('post_id', candidatePostIds);
      hiddenPostIds = hiddenRows
          .map((row) => row['post_id'] as String)
          .toSet();
    } catch (error) {
      debugPrint('Could not load feed-hiding preferences: $error');
      hiddenPostIds = const <String>{};
    }
    final visibleRows = rows
        .where((row) => !hiddenPostIds.contains(row['id']))
        .take(limit)
        .toList(growable: false);
    if (visibleRows.isEmpty) return const [];

    final postIds = visibleRows
        .map((row) => row['id'] as String)
        .toList(growable: false);
    final engagementIds = await Future.wait<Set<String>>([
      _fetchPostIds(
        table: 'post_likes',
        column: 'post_id',
        userColumn: 'user_id',
        userId: userId,
        postIds: postIds,
      ).catchError((Object error) {
        debugPrint('Could not load like state for the feed: $error');
        return <String>{};
      }),
      _fetchPostIds(
        table: 'post_saves',
        column: 'post_id',
        userColumn: 'user_id',
        userId: userId,
        postIds: postIds,
      ).catchError((Object error) {
        debugPrint('Could not load save state for the feed: $error');
        return <String>{};
      }),
      _fetchPostIds(
        table: 'post_reposts',
        column: 'post_id',
        userColumn: 'user_id',
        userId: userId,
        postIds: postIds,
      ).catchError((Object error) {
        debugPrint('Could not load repost state for the feed: $error');
        return <String>{};
      }),
    ]);
    final likedIds = engagementIds[0];
    final savedIds = engagementIds[1];
    final repostedIds = engagementIds[2];

    return Future.wait(
      visibleRows.map((rawRow) async {
        final row = Map<String, dynamic>.from(rawRow);
        final authorValue = row['author'];
        final author = authorValue is Map
            ? Map<String, dynamic>.from(authorValue)
            : const <String, dynamic>{};
        final rawMedia = row['media'];
        final mediaRows = rawMedia is List
            ? rawMedia
                  .map((item) => Map<String, dynamic>.from(item as Map))
                  .toList()
            : <Map<String, dynamic>>[];

        mediaRows.sort(
          (a, b) => (a['sort_order'] as int? ?? 0).compareTo(
            b['sort_order'] as int? ?? 0,
          ),
        );

        final hydratedMedia = await Future.wait(
          mediaRows.map((item) async {
            try {
              final path = item['storage_path'] as String;
              final url = await _signedUrl(path);
              final thumbnailPath = item['thumbnail_path'] as String?;
              String? thumbnailUrl;
              if (thumbnailPath != null) {
                try {
                  thumbnailUrl = await _signedUrl(thumbnailPath);
                } catch (error) {
                  debugPrint('Could not sign a post thumbnail: $error');
                }
              }

              return SocialMediaItem.fromMap(
                item,
                url: url,
                thumbnailUrl: thumbnailUrl,
              );
            } catch (error) {
              // A single expired or removed asset must not blank the whole feed.
              debugPrint('Skipping unavailable post media: $error');
              return null;
            }
          }),
        );
        final media = hydratedMedia.whereType<SocialMediaItem>().toList();

        final rawTopics = row['topics'];
        final topicLabels = rawTopics is List
            ? rawTopics
                  .whereType<Map<String, dynamic>>()
                  .map((item) {
                    final topicValue = item['topic'];
                    if (topicValue is! Map<String, dynamic>) return null;
                    return topicValue['label'] as String?;
                  })
                  .whereType<String>()
                  .toList(growable: false)
            : const <String>[];
        final topicSlugs = rawTopics is List
            ? rawTopics
                  .whereType<Map<String, dynamic>>()
                  .map((item) {
                    final topicValue = item['topic'];
                    if (topicValue is! Map<String, dynamic>) return null;
                    return topicValue['slug'] as String?;
                  })
                  .whereType<String>()
                  .toList(growable: false)
            : const <String>[];

        final rawStack = row['tech_stack'];
        final techStack = rawStack is List
            ? rawStack
                  .map((item) => item.toString().trim())
                  .where((item) => item.isNotEmpty)
                  .toList(growable: false)
            : const <String>[];

        final authorId = row['author_id'] as String;
        return SocialPost(
          id: row['id'] as String,
          authorId: authorId,
          authorUsername: author['username'] as String? ?? 'developer',
          authorDisplayName: author['display_name'] as String? ?? 'Developer',
          authorAvatarUrl: author['avatar_url'] as String?,
          format: switch (row['post_format']) {
            'reel' => SocialPostFormat.reel,
            'video' => SocialPostFormat.video,
            _ => SocialPostFormat.post,
          },
          postType: row['post_type'] as String? ?? 'project_showcase',
          title: row['title'] as String?,
          caption: row['body'] as String? ?? '',
          media: media,
          likesCount: row['likes_count'] as int? ?? 0,
          commentsCount: row['comments_count'] as int? ?? 0,
          commentsEnabled: row['comments_enabled'] as bool? ?? true,
          repostsCount: row['reposts_count'] as int? ?? 0,
          viewsCount: row['views_count'] as int? ?? 0,
          isLiked: likedIds.contains(row['id']),
          isSaved: savedIds.contains(row['id']),
          isReposted: repostedIds.contains(row['id']),
          isFollowing: authorId == userId || followedIds.contains(authorId),
          createdAt:
              DateTime.tryParse(
                row['created_at'] as String? ?? '',
              )?.toLocal() ??
              DateTime.now(),
          repositoryUrl: row['repository_url'] as String?,
          projectUrl: row['project_url'] as String?,
          techStack: techStack,
          topics: topicLabels,
          topicSlugs: topicSlugs,
        );
      }),
    );
  }

  Future<void> toggleTopicFollow(
    String topicId, {
    required bool currentlyFollowing,
  }) async {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in to follow topics.');
    }

    if (currentlyFollowing) {
      await _client
          .from('user_topic_follows')
          .delete()
          .eq('user_id', userId)
          .eq('topic_id', topicId);
      return;
    }

    await _client.from('user_topic_follows').insert({
      'user_id': userId,
      'topic_id': topicId,
    });
  }

  Future<FeedPreferences> fetchFeedPreferences() async {
    final userId = _userId;
    if (userId == null) {
      return const FeedPreferences(
        defaultFeedMode: 'recommended',
        experimentVariant: 'balanced_v1',
      );
    }

    final row = await _client
        .from('feed_experiment_assignments')
        .select('default_feed_mode, variant')
        .eq('user_id', userId)
        .maybeSingle();

    return FeedPreferences(
      defaultFeedMode: row?['default_feed_mode'] as String? ?? 'recommended',
      experimentVariant: row?['variant'] as String? ?? 'balanced_v1',
    );
  }

  Future<void> updateDefaultFeedMode(String mode) async {
    const allowedModes = {'recommended', 'latest', 'following'};
    if (!allowedModes.contains(mode)) {
      throw ArgumentError.value(mode, 'mode');
    }
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in to change feed preferences.');
    }

    await _client
        .from('feed_experiment_assignments')
        .update({'default_feed_mode': mode})
        .eq('user_id', userId);
  }

  Future<void> markNotInterested(String postId) async {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in to manage your feed.');
    }

    await _client.from('user_post_feedback').upsert({
      'user_id': userId,
      'post_id': postId,
      'feedback': 'not_interested',
    }, onConflict: 'user_id,post_id');
  }

  Future<List<SocialPost>> fetchLatestPosts({int limit = 30}) async {
    final posts = await fetchPosts(limit: limit);
    await _recordFeedDelivery(
      posts,
      feedMode: 'latest',
      rankingVariant: 'latest_control_v1',
    );
    return posts;
  }

  Future<List<SocialPost>> fetchFollowingPosts({int limit = 30}) async {
    final posts = await fetchPosts(followingOnly: true, limit: limit);
    await _recordFeedDelivery(
      posts,
      feedMode: 'following',
      rankingVariant: 'following_chronological_v1',
    );
    return posts;
  }

  Future<List<SocialPost>> fetchRecommendedPosts({
    int limit = 30,
    FeedPreferences? feedPreferences,
  }) async {
    final userId = _userId;
    if (userId == null) return const [];

    FeedPreferences preferences;
    if (feedPreferences != null) {
      // Home already fetched this setting; reuse it instead of issuing a
      // second preference query during the initial launch.
      preferences = feedPreferences;
    } else {
      try {
        preferences = await fetchFeedPreferences();
      } catch (error) {
        debugPrint('Using chronological recommendations after preference error: $error');
        preferences = const FeedPreferences(
          defaultFeedMode: 'recommended',
          experimentVariant: 'chronological_control_v1',
        );
      }
    }
    final candidates = await fetchPosts(limit: 60);

    if (preferences.experimentVariant == 'chronological_control_v1') {
      final chronological = candidates.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final selected = chronological.take(limit).toList(growable: false);
      await _recordFeedDelivery(
        selected,
        feedMode: 'recommended',
        rankingVariant: 'chronological_control_v1',
      );
      return selected;
    }

    var followedTopicSlugs = <String>{};
    try {
      final followedRows = await _client
          .from('user_topic_follows')
          .select('topic_id')
          .eq('user_id', userId);
      final topicIds = followedRows
          .map((row) => row['topic_id'] as String)
          .toList(growable: false);
      if (topicIds.isNotEmpty) {
        followedTopicSlugs = (await _client
                .from('creator_topics')
                .select('slug')
                .inFilter('id', topicIds))
            .map((row) => row['slug'] as String)
            .toSet();
      }
    } catch (error) {
      // Topic affinity is optional; keep the For You feed usable without it.
      debugPrint('Could not load followed topics for ranking: $error');
    }

    final ranked = FeedRanker.rank(
      posts: candidates,
      followedTopicSlugs: followedTopicSlugs,
      now: DateTime.now(),
      limit: limit,
    );
    await _recordFeedDelivery(
      ranked.posts,
      feedMode: 'recommended',
      rankingVariant: 'balanced_v1',
      scores: ranked.scores,
    );
    return ranked.posts;
  }

  Future<void> _recordFeedDelivery(
    List<SocialPost> posts, {
    required String feedMode,
    required String rankingVariant,
    Map<String, double> scores = const <String, double>{},
  }) async {
    final userId = _userId;
    if (userId == null || posts.isEmpty) return;

    final rows = <Map<String, dynamic>>[];
    for (var index = 0; index < posts.length && index < 100; index++) {
      final post = posts[index];
      rows.add({
        'user_id': userId,
        'post_id': post.id,
        'feed_mode': feedMode,
        'ranking_variant': rankingVariant,
        'position': index + 1,
        'ranking_score': scores[post.id] ?? 0,
      });
    }

    try {
      await _client
          .from('feed_delivery_events')
          .upsert(
            rows,
            onConflict:
                'user_id,post_id,feed_mode,ranking_variant,delivered_on',
            ignoreDuplicates: true,
          );
    } catch (_) {
      // Analytics are best-effort and must never interrupt feed rendering.
    }
  }

  Future<List<SocialPost>> fetchReels({
    bool popular = false,
    int limit = 20,
    int offset = 0,
  }) {
    return fetchPosts(
      format: 'reel',
      popular: popular,
      includeLongVideos: true,
      limit: limit,
      offset: offset,
    );
  }

  Future<List<SocialStory>> fetchStories() async {
    final userId = _userId;
    if (userId == null) return const [];

    final now = DateTime.now().toUtc().toIso8601String();
    final rows = await _client
        .from('stories')
        .select(
          'id, author_id, storage_path, media_type, caption, created_at, '
          'expires_at, author:profiles!stories_author_id_fkey('
          'id, username, display_name, avatar_url)',
        )
        .gt('expires_at', now)
        .order('created_at', ascending: false)
        .limit(50);

    if (rows.isEmpty) return const [];

    final storyIds = rows
        .map((row) => row['id'] as String)
        .toList(growable: false);
    final viewedRows = await _client
        .from('story_views')
        .select('story_id')
        .eq('viewer_id', userId)
        .inFilter('story_id', storyIds);
    final viewedIds = viewedRows
        .map((row) => row['story_id'] as String)
        .toSet();

    final hydratedStories = await Future.wait(
      rows.map((rawRow) async {
        try {
          final row = Map<String, dynamic>.from(rawRow);
          final authorValue = row['author'];
          final author = authorValue is Map
              ? Map<String, dynamic>.from(authorValue)
              : const <String, dynamic>{};
          final path = row['storage_path'] as String;

          return SocialStory(
            id: row['id'] as String,
            authorId: row['author_id'] as String,
            authorUsername: author['username'] as String? ?? 'developer',
            authorDisplayName: author['display_name'] as String? ?? 'Developer',
            authorAvatarUrl: author['avatar_url'] as String?,
            mediaType: row['media_type'] == 'video'
                ? SocialMediaType.video
                : SocialMediaType.image,
            mediaUrl: await _signedUrl(path),
            caption: row['caption'] as String? ?? '',
            createdAt:
                DateTime.tryParse(
                  row['created_at'] as String? ?? '',
                )?.toLocal() ??
                DateTime.now(),
            expiresAt:
                DateTime.tryParse(
                  row['expires_at'] as String? ?? '',
                )?.toLocal() ??
                DateTime.now(),
            isViewed: viewedIds.contains(row['id']),
          );
        } catch (error) {
          // One unavailable Story asset should not hide the rest of the rail.
          debugPrint('Skipping unavailable Story media: $error');
          return null;
        }
      }),
    );
    final stories = hydratedStories.whereType<SocialStory>().toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return stories;
  }

  Future<List<SocialComment>> fetchComments(String postId) async {
    final rows = await _client
        .from('post_comments')
        .select(
          'id, post_id, author_id, body, created_at, '
          'author:profiles!post_comments_author_id_fkey('
          'id, username, display_name, avatar_url)',
        )
        .eq('post_id', postId)
        .order('created_at', ascending: true)
        .limit(100);

    return rows
        .map((row) => SocialComment.fromMap(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  Future<List<SocialCreator>> searchCreators(String query) async {
    final userId = _userId;
    if (userId == null || query.trim().isEmpty) return const [];

    final safeQuery = query
        .trim()
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
    final rows = await _client
        .from('profiles')
        .select('id, username, display_name, bio, avatar_url, is_private')
        .ilike('username', '%$safeQuery%')
        .neq('id', userId)
        .limit(30);

    if (rows.isEmpty) return const [];

    final ids = rows.map((row) => row['id'] as String).toList(growable: false);
    final following = await _client
        .from('follows')
        .select('following_id')
        .eq('follower_id', userId)
        .eq('status', 'accepted')
        .inFilter('following_id', ids);
    final followingIds = following
        .map((row) => row['following_id'] as String)
        .toSet();

    return rows
        .map((row) {
          return SocialCreator.fromMap(
            Map<String, dynamic>.from(row),
            isFollowing: followingIds.contains(row['id']),
          );
        })
        .toList(growable: false);
  }

  Future<List<SocialCreator>> fetchSuggestedCreators({int limit = 12}) async {
    final userId = _userId;
    if (userId == null || limit <= 0) return const [];

    final relations = await _client
        .from('follows')
        .select('following_id')
        .eq('follower_id', userId);
    final existingFollowingIds = relations
        .map((row) => row['following_id'] as String)
        .toSet();

    final rows = await _client
        .from('profiles')
        .select('id, username, display_name, bio, avatar_url, is_private')
        .neq('id', userId)
        .order('created_at', ascending: false)
        .limit(limit * 4);

    return rows
        .where((row) => !existingFollowingIds.contains(row['id']))
        .take(limit)
        .map(
          (row) => SocialCreator.fromMap(
            Map<String, dynamic>.from(row),
            isFollowing: false,
          ),
        )
        .toList(growable: false);
  }

  Future<void> publishPost({
    required String caption,
    required List<XFile> mediaFiles,
    required String format,
    required void Function(double progress) onProgress,
    String postType = 'project_showcase',
    String? title,
    String? repositoryUrl,
    String? projectUrl,
    List<String> techStack = const <String>[],
    List<String> topicSlugs = const <String>[],
    List<String> altTexts = const <String>[],
    List<String> transcripts = const <String>[],
    List<List<SocialCaptionCue>> captionTracks =
        const <List<SocialCaptionCue>>[],
    String visibility = 'public',
    XFile? coverFile,
    List<double?> mediaDurationsSeconds = const <double?>[],
  }) async {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in before publishing.');
    }
    if (format != 'post' && format != 'reel' && format != 'video') {
      throw ArgumentError.value(format, 'format');
    }
    if (caption.trim().isEmpty) {
      throw ArgumentError('A caption is required before publishing.');
    }
    if (visibility != 'public' && visibility != 'followers') {
      throw ArgumentError.value(visibility, 'visibility');
    }
    if (topicSlugs.length > 5 ||
        topicSlugs.toSet().length != topicSlugs.length) {
      throw ArgumentError('Choose up to five unique topics.');
    }
    if (coverFile != null &&
        ((format != 'reel' && format != 'video') || _isVideo(coverFile))) {
      throw ArgumentError(
        'A custom cover is only supported for Reels and must be an image.',
      );
    }
    if (format == 'post' && mediaFiles.any(_isVideo)) {
      throw ArgumentError('Video files must be published as Reels.');
    }
    if (mediaFiles.length > maxPostMedia) {
      throw ArgumentError(
        'A post can contain at most $maxPostMedia media items.',
      );
    }
    if ((format == 'reel' || format == 'video') &&
        (mediaFiles.length != 1 || !_isVideo(mediaFiles.first))) {
      throw ArgumentError('A Reel or long video must contain one video file.');
    }
    _validateCaptionTracks(
      format: format,
      mediaFiles: mediaFiles,
      captionTracks: captionTracks,
    );

    final mediaPaths = <String>[];
    String? coverPath;
    String? createdPostId;
    try {
      for (var i = 0; i < mediaFiles.length; i++) {
        final path = await _uploadMedia(
          mediaFiles[i],
          folder: format == 'post' ? 'posts' : 'reels',
          onProgress: (fileProgress) {
            final total = mediaFiles.isEmpty ? 1 : mediaFiles.length;
            onProgress((i + fileProgress) / total);
          },
        );
        mediaPaths.add(path);
      }

      if (coverFile != null) {
        coverPath = await _uploadMedia(
          coverFile,
          folder: 'post-covers',
          onProgress: (_) {},
        );
      }

      final row = await _client
          .from('posts')
          .insert({
            'author_id': userId,
            'post_type': postType,
            'post_format': format,
            'title': _trimToNull(title),
            'body': caption.trim(),
            'repository_url': _trimToNull(repositoryUrl),
            'project_url': _trimToNull(projectUrl),
            'tech_stack': techStack,
            'visibility': visibility,
          })
          .select('id')
          .single();

      final postId = row['id'] as String;
      createdPostId = postId;
      if (mediaPaths.isNotEmpty) {
        try {
          await _client.from('post_media').insert([
            for (var i = 0; i < mediaPaths.length; i++)
              {
                'post_id': postId,
                'storage_path': mediaPaths[i],
                'media_type': _isVideo(mediaFiles[i]) ? 'video' : 'image',
                'thumbnail_path': i == 0 && coverPath != null
                    ? coverPath
                    : null,
                'alt_text': i < altTexts.length
                    ? _trimToNull(altTexts[i])
                    : null,
                'transcript': i < transcripts.length
                    ? _trimToNull(transcripts[i])
                    : null,
                'caption_tracks': i < captionTracks.length
                    ? captionTracks[i].map((cue) => cue.toJson()).toList()
                    : <Map<String, Object>>[],
                'duration_seconds': i < mediaDurationsSeconds.length
                    ? mediaDurationsSeconds[i]
                    : null,
                'sort_order': i,
              },
          ]);
        } catch (_) {
          await _client.from('posts').delete().eq('id', postId);
          rethrow;
        }
      }

      if (topicSlugs.isNotEmpty) {
        final topicRows = await _client
            .from('creator_topics')
            .select('id, slug')
            .eq('is_active', true)
            .inFilter('slug', topicSlugs);
        if (topicRows.length != topicSlugs.length) {
          throw ArgumentError(
            'One or more selected topics are no longer available.',
          );
        }
        await _client.from('post_topic_tags').insert([
          for (final topic in topicRows)
            {'post_id': postId, 'topic_id': topic['id']},
        ]);
      }
      onProgress(1);
    } catch (_) {
      if (createdPostId != null) {
        try {
          await _client.from('posts').delete().eq('id', createdPostId);
        } catch (_) {
          // Preserve the original publishing error.
        }
      }
      final cleanupPaths = <String>[...mediaPaths, ?coverPath];
      if (cleanupPaths.isNotEmpty) {
        try {
          await _client.storage.from(mediaBucket).remove(cleanupPaths);
        } catch (_) {
          // Preserve the original publishing error.
        }
      }
      rethrow;
    }
  }

  Future<void> publishStory({
    required XFile mediaFile,
    required String caption,
    required void Function(double progress) onProgress,
  }) async {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in before publishing a story.');
    }

    final path = await _uploadMedia(
      mediaFile,
      folder: 'stories',
      onProgress: onProgress,
    );

    try {
      await _client.from('stories').insert({
        'author_id': userId,
        'storage_path': path,
        'media_type': _isVideo(mediaFile) ? 'video' : 'image',
        'caption': caption.trim(),
      });
      onProgress(1);
    } catch (_) {
      await _client.storage.from(mediaBucket).remove([path]);
      rethrow;
    }
  }

  Future<void> toggleLike(String postId, {required bool currentlyLiked}) async {
    final userId = _userId;
    if (userId == null) throw const AuthException('Sign in to like posts.');

    if (currentlyLiked) {
      await _client
          .from('post_likes')
          .delete()
          .eq('post_id', postId)
          .eq('user_id', userId);
    } else {
      await _client.from('post_likes').insert({
        'post_id': postId,
        'user_id': userId,
      });
    }
  }

  Future<void> toggleSave(String postId, {required bool currentlySaved}) async {
    final userId = _userId;
    if (userId == null) throw const AuthException('Sign in to save posts.');

    if (currentlySaved) {
      await _client
          .from('post_saves')
          .delete()
          .eq('post_id', postId)
          .eq('user_id', userId);
    } else {
      await _client.from('post_saves').insert({
        'post_id': postId,
        'user_id': userId,
      });
    }
  }

  Future<void> toggleRepost(
    String postId, {
    required bool currentlyReposted,
  }) async {
    final userId = _userId;
    if (userId == null) throw const AuthException('Sign in to repost.');

    if (currentlyReposted) {
      await _client
          .from('post_reposts')
          .delete()
          .eq('post_id', postId)
          .eq('user_id', userId);
    } else {
      await _client.from('post_reposts').insert({
        'post_id': postId,
        'user_id': userId,
      });
    }
  }

  Future<void> updatePost({
    required String postId,
    required String title,
    required String caption,
    String? repositoryUrl,
    String? projectUrl,
  }) async {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in before editing your post.');
    }
    final trimmedCaption = caption.trim();
    if (trimmedCaption.isEmpty || trimmedCaption.length > 3000) {
      throw ArgumentError('A post caption must contain 1–3000 characters.');
    }
    final updated = await _client
        .from('posts')
        .update({
          'title': _trimToNull(title),
          'body': trimmedCaption,
          'repository_url': _trimToNull(repositoryUrl),
          'project_url': _trimToNull(projectUrl),
        })
        .eq('id', postId)
        .eq('author_id', userId)
        .select('id')
        .maybeSingle();
    if (updated == null) {
      throw StateError('This post is no longer available to edit.');
    }
  }

  Future<void> setPostCommentsEnabled(
    String postId, {
    required bool enabled,
  }) async {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in before changing post settings.');
    }
    final updated = await _client
        .from('posts')
        .update({'comments_enabled': enabled})
        .eq('id', postId)
        .eq('author_id', userId)
        .select('id')
        .maybeSingle();
    if (updated == null) {
      throw StateError('This post is no longer available to manage.');
    }
  }

  Future<bool> deletePost(String postId) async {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in before deleting a post.');
    }

    final mediaRows = await _client
        .from('post_media')
        .select('storage_path, thumbnail_path')
        .eq('post_id', postId);
    final deleted = await _client
        .from('posts')
        .delete()
        .eq('id', postId)
        .eq('author_id', userId)
        .select('id');
    if (deleted.isEmpty) return false;

    final storagePaths = <String>{};
    for (final row in mediaRows) {
      final storagePath = row['storage_path'] as String?;
      final thumbnailPath = row['thumbnail_path'] as String?;
      if (storagePath != null && storagePath.isNotEmpty) {
        storagePaths.add(_bucketRelativePath(storagePath));
      }
      if (thumbnailPath != null && thumbnailPath.isNotEmpty) {
        storagePaths.add(_bucketRelativePath(thumbnailPath));
      }
    }
    if (storagePaths.isNotEmpty) {
      try {
        await _client.storage.from(mediaBucket).remove(storagePaths.toList());
      } catch (error) {
        debugPrint('Post deleted; media cleanup will need retry: $error');
      }
    }
    return true;
  }

  Future<void> addComment(String postId, String body) async {
    final userId = _userId;
    final trimmed = body.trim();
    if (userId == null) throw const AuthException('Sign in to comment.');
    if (trimmed.isEmpty || trimmed.length > 1000) {
      throw ArgumentError('Comments must contain 1–1000 characters.');
    }

    await _client.from('post_comments').insert({
      'post_id': postId,
      'author_id': userId,
      'body': trimmed,
    });
  }

  Future<String> toggleFollow(String targetUserId) async {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in to follow creators.');
    }
    if (targetUserId == userId) return 'self';

    // Delete either an accepted follow or a pending private-account request.
    final existing = await _client
        .from('follows')
        .select('status')
        .eq('follower_id', userId)
        .eq('following_id', targetUserId)
        .maybeSingle();

    if (existing != null) {
      await _client
          .from('follows')
          .delete()
          .eq('follower_id', userId)
          .eq('following_id', targetUserId);
      return 'none';
    }

    final profile = await _client
        .from('profiles')
        .select('is_private')
        .eq('id', targetUserId)
        .single();
    final isPrivate = profile['is_private'] as bool? ?? false;

    await _client.from('follows').insert({
      'follower_id': userId,
      'following_id': targetUserId,
      'status': isPrivate ? 'pending' : 'accepted',
    });
    return isPrivate ? 'pending' : 'accepted';
  }

  Future<void> markStoryViewed(String storyId) async {
    final userId = _userId;
    if (userId == null) return;

    await _client
        .from('story_views')
        .upsert(
          {'story_id': storyId, 'viewer_id': userId},
          onConflict: 'story_id,viewer_id',
          ignoreDuplicates: true,
        );
  }

  Future<void> submitPostReport(String postId, String reason) async {
    final userId = _userId;
    if (userId == null) throw const AuthException('Sign in to report content.');

    await _client.from('content_reports').insert({
      'reporter_id': userId,
      'target_type': 'post',
      'target_id': postId,
      'reason': reason,
    });
  }

  Future<void> blockUser(String targetUserId) async {
    final userId = _userId;
    if (userId == null) throw const AuthException('Sign in to block accounts.');
    if (targetUserId == userId) return;

    await _client.from('user_blocks').insert({
      'blocker_id': userId,
      'blocked_id': targetUserId,
    });
  }

  Future<List<CreatorTopic>> fetchCreatorTopics() async {
    final rows = await _client
        .from('creator_topics')
        .select('id, slug, label, sort_order')
        .eq('is_active', true)
        .order('sort_order', ascending: true);
    final userId = _userId;
    final followedRows = userId == null
        ? const <Map<String, dynamic>>[]
        : await _client
              .from('user_topic_follows')
              .select('topic_id')
              .eq('user_id', userId);
    final followedIds = followedRows
        .map((row) => row['topic_id'] as String)
        .toSet();

    return rows
        .map((row) {
          final values = Map<String, dynamic>.from(row);
          values['is_followed'] = followedIds.contains(values['id']);
          return CreatorTopic.fromMap(values);
        })
        .toList(growable: false);
  }

  Future<List<CreatorDraft>> fetchCreatorDrafts() async {
    final rows = await _client
        .from('creator_drafts')
        .select(
          'id, author_id, post_type, post_format, title, body, repository_url, '
          'project_url, tech_stack, topic_slugs, visibility, media, status, '
          'scheduled_at, published_post_id, attempt_count, last_error, '
          'created_at, updated_at',
        )
        .order('updated_at', ascending: false)
        .limit(100);

    return Future.wait(
      rows.map((raw) async {
        final row = Map<String, dynamic>.from(raw);
        final rawMedia = row['media'];
        if (rawMedia is List) {
          final hydrated = await Future.wait(
            rawMedia.map((value) async {
              if (value is! Map) return value;
              final item = Map<String, dynamic>.from(value);
              final path = item['storage_path'] as String?;
              final thumbnailPath = item['thumbnail_path'] as String?;
              item['url'] = path == null ? null : await _signedUrl(path);
              item['thumbnail_url'] = thumbnailPath == null
                  ? null
                  : await _signedUrl(thumbnailPath);
              return item;
            }),
          );
          row['media'] = hydrated;
        }
        return CreatorDraft.fromMap(row);
      }),
    );
  }

  Future<CreatorDraft> fetchCreatorDraft(String draftId) async {
    final row = await _client
        .from('creator_drafts')
        .select(
          'id, author_id, post_type, post_format, title, body, repository_url, '
          'project_url, tech_stack, topic_slugs, visibility, media, status, '
          'scheduled_at, published_post_id, attempt_count, last_error, '
          'created_at, updated_at',
        )
        .eq('id', draftId)
        .single();

    final map = Map<String, dynamic>.from(row);
    final rawMedia = map['media'];
    if (rawMedia is List) {
      map['media'] = await Future.wait(
        rawMedia.map((value) async {
          if (value is! Map) return value;
          final item = Map<String, dynamic>.from(value);
          final path = item['storage_path'] as String?;
          final thumbnailPath = item['thumbnail_path'] as String?;
          item['url'] = path == null ? null : await _signedUrl(path);
          item['thumbnail_url'] = thumbnailPath == null
              ? null
              : await _signedUrl(thumbnailPath);
          return item;
        }),
      );
    }
    return CreatorDraft.fromMap(map);
  }

  Future<String> createCreatorDraft({
    required String caption,
    required List<XFile> mediaFiles,
    required String format,
    String postType = 'project_showcase',
    String? title,
    String? repositoryUrl,
    String? projectUrl,
    List<String> techStack = const <String>[],
    List<String> topicSlugs = const <String>[],
    List<String> altTexts = const <String>[],
    List<String> transcripts = const <String>[],
    List<List<SocialCaptionCue>> captionTracks =
        const <List<SocialCaptionCue>>[],
    String visibility = 'public',
    XFile? coverFile,
    DateTime? scheduledAt,
    List<double?> mediaDurationsSeconds = const <double?>[],
    required void Function(double progress) onProgress,
  }) async {
    final userId = _userId;
    if (userId == null) {
      throw const AuthException('Sign in before saving a draft.');
    }
    if (format != 'post' && format != 'reel' && format != 'video') {
      throw ArgumentError.value(format, 'format');
    }
    if ((format == 'reel' || format == 'video') &&
        (mediaFiles.length != 1 || !_isVideo(mediaFiles.first))) {
      throw ArgumentError('A Reel or long video must contain exactly one video.');
    }
    _validateCaptionTracks(
      format: format,
      mediaFiles: mediaFiles,
      captionTracks: captionTracks,
    );
    if (format == 'post' && mediaFiles.any(_isVideo)) {
      throw ArgumentError('Video files must be published as Reels.');
    }
    if (scheduledAt != null && caption.trim().isEmpty) {
      throw ArgumentError('Add a caption before scheduling this post.');
    }
    if (coverFile != null &&
        (mediaFiles.isEmpty || (format != 'reel' && format != 'video'))) {
      throw ArgumentError('Choose a video before adding a cover.');
    }
    if (mediaFiles.length > maxPostMedia ||
        topicSlugs.length > 5 ||
        techStack.length > 8) {
      throw ArgumentError('The draft exceeds a supported selection limit.');
    }
    if (visibility != 'public' && visibility != 'followers') {
      throw ArgumentError.value(visibility, 'visibility');
    }
    if (coverFile != null && _isVideo(coverFile)) {
      throw ArgumentError('A video cover must be an image.');
    }

    final storedPaths = <String>[];
    try {
      final media = <Map<String, dynamic>>[];
      for (var index = 0; index < mediaFiles.length; index++) {
        final file = mediaFiles[index];
        final path = await _uploadMedia(
          file,
          folder: 'creator-drafts',
          onProgress: (value) =>
              onProgress((index + value) / (mediaFiles.length + 1)),
        );
        storedPaths.add(path);
        media.add({
          'storage_path': path,
          'media_type': _isVideo(file) ? 'video' : 'image',
          'sort_order': index,
          'alt_text': index < altTexts.length ? altTexts[index].trim() : '',
          'transcript': index < transcripts.length
              ? transcripts[index].trim()
              : '',
          'caption_tracks': index < captionTracks.length
              ? captionTracks[index].map((cue) => cue.toJson()).toList()
              : <Map<String, Object>>[],
          'duration_seconds': index < mediaDurationsSeconds.length
              ? mediaDurationsSeconds[index]
              : null,
        });
      }

      String? coverPath;
      if (coverFile != null) {
        coverPath = await _uploadMedia(
          coverFile,
          folder: 'creator-drafts',
          onProgress: (value) =>
              onProgress((mediaFiles.length + value) / (mediaFiles.length + 1)),
        );
        storedPaths.add(coverPath);
        if (media.isNotEmpty) {
          media.first['thumbnail_path'] = coverPath;
        }
      }

      final row = await _client
          .from('creator_drafts')
          .insert({
            'author_id': userId,
            'post_type': postType,
            'post_format': format,
            'title': _trimToNull(title),
            'body': caption.trim(),
            'repository_url': _trimToNull(repositoryUrl),
            'project_url': _trimToNull(projectUrl),
            'tech_stack': techStack,
            'topic_slugs': topicSlugs,
            'visibility': visibility,
            'media': media,
            'status': scheduledAt == null ? 'draft' : 'scheduled',
            'scheduled_at': scheduledAt?.toUtc().toIso8601String(),
          })
          .select('id')
          .single();
      onProgress(1);
      return row['id'] as String;
    } catch (_) {
      if (storedPaths.isNotEmpty) {
        try {
          await _client.storage.from(mediaBucket).remove(storedPaths);
        } catch (_) {
          // Keep the original error; an orphaned private object can be cleaned later.
        }
      }
      rethrow;
    }
  }

  Future<void> updateCreatorDraft({
    required String draftId,
    required String caption,
    String? title,
    String? repositoryUrl,
    String? projectUrl,
    List<String>? techStack,
    List<String>? topicSlugs,
    String? visibility,
    required DateTime? scheduledAt,
  }) async {
    final values = <String, dynamic>{
      'body': caption.trim(),
      'title': _trimToNull(title),
      'repository_url': _trimToNull(repositoryUrl),
      'project_url': _trimToNull(projectUrl),
      'status': scheduledAt == null ? 'draft' : 'scheduled',
      'scheduled_at': scheduledAt?.toUtc().toIso8601String(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (techStack != null) values['tech_stack'] = techStack;
    if (topicSlugs != null) values['topic_slugs'] = topicSlugs;
    if (visibility != null) values['visibility'] = visibility;

    await _client.from('creator_drafts').update(values).eq('id', draftId);
  }

  Future<void> deleteCreatorDraft(String draftId) async {
    final row = await _client
        .from('creator_drafts')
        .select('media')
        .eq('id', draftId)
        .single();
    final rawMedia = row['media'];
    final paths = <String>[];
    if (rawMedia is List) {
      for (final value in rawMedia) {
        if (value is Map) {
          final item = Map<String, dynamic>.from(value);
          final path = item['storage_path'] as String?;
          final thumbnail = item['thumbnail_path'] as String?;
          if (path != null) paths.add(path);
          if (thumbnail != null) paths.add(thumbnail);
        }
      }
    }
    await _client.from('creator_drafts').delete().eq('id', draftId);
    final uniquePaths = paths.toSet().toList(growable: false);
    if (uniquePaths.isNotEmpty) {
      await _client.storage.from(mediaBucket).remove(uniquePaths);
    }
  }

  Future<String> publishCreatorDraft(String draftId) async {
    return await _client.rpc<String>(
      'publish_creator_draft',
      params: {'p_draft_id': draftId},
    );
  }

  Future<CreatorAnalytics> fetchCreatorAnalytics() async {
    final result = await _client.rpc<Map<String, dynamic>>(
      'get_creator_analytics',
    );
    return CreatorAnalytics.fromMap(result);
  }

  Future<List<String>> _fetchFollowingIds(String userId) async {
    final rows = await _client
        .from('follows')
        .select('following_id')
        .eq('follower_id', userId)
        .eq('status', 'accepted')
        .limit(500);
    return rows.map((row) => row['following_id'] as String).toList();
  }

  Future<Set<String>> _fetchPostIds({
    required String table,
    required String column,
    required String userColumn,
    required String userId,
    required List<String> postIds,
  }) async {
    if (postIds.isEmpty) {
      return const {};
    }
    final rows = await _client
        .from(table)
        .select(column)
        .eq(userColumn, userId)
        .inFilter(column, postIds);
    return rows.map((row) => row[column] as String).toSet();
  }

  String _bucketRelativePath(String path) {
    final cleanPath = path.trim().replaceFirst(RegExp(r'^/+'), '');
    final bucketPrefix = '$mediaBucket/';
    return cleanPath.startsWith(bucketPrefix)
        ? cleanPath.substring(bucketPrefix.length)
        : cleanPath;
  }

  String _normalizeUploadedPath(String path, String userId) {
    final relativePath = _bucketRelativePath(path);
    if (!relativePath.startsWith('$userId/')) {
      throw StateError('Storage returned an unexpected media path.');
    }
    return relativePath;
  }

  Future<String> _signedUrl(String path) {
    return _client.storage
        .from(mediaBucket)
        .createSignedUrl(_bucketRelativePath(path), _signedUrlLifetimeSeconds);
  }

  Future<String> _uploadMedia(
    XFile file, {
    required String folder,
    required void Function(double progress) onProgress,
  }) async {
    final userId = _userId;
    final session = _client.auth.currentSession;
    if (userId == null || session == null) {
      throw const AuthException('Your session expired. Sign in again.');
    }

    final size = await file.length();
    if (size <= 0 || size > maxMediaBytes) {
      throw ArgumentError('Media must be between 1 byte and 100 MB.');
    }

    final mimeType = file.mimeType ?? _mimeTypeFromName(file.name);
    final extension = _extensionFromName(file.name, mimeType);
    final objectName =
        '$userId/$folder/${DateTime.now().microsecondsSinceEpoch}.$extension';

    if (size <= tusChunkSize) {
      final bytes = await file.readAsBytes();
      final uploadedPath = await _client.storage
          .from(mediaBucket)
          .uploadBinary(
            objectName,
            bytes,
            fileOptions: FileOptions(
              contentType: mimeType,
              cacheControl: '3600',
              upsert: false,
            ),
          );
      onProgress(1);
      return _normalizeUploadedPath(uploadedPath, userId);
    }

    final projectRef = Uri.parse(AppConfig.supabaseUrl).host.split('.').first;
    final endpoint =
        'https://$projectRef.storage.supabase.co/storage/v1/upload/resumable';
    final client = TusClient(
      url: endpoint,
      file: file,
      chunkSize: tusChunkSize,
      headers: {
        'Authorization': 'Bearer ${session.accessToken}',
        'apikey': AppConfig.supabasePublishableKey,
        'x-upsert': 'false',
      },
      metadata: {
        'bucketName': mediaBucket,
        'objectName': objectName,
        'contentType': mimeType,
        'cacheControl': '3600',
      },
    );

    final completer = Completer<void>();
    await client.startUpload(
      onProgress: (count, total, response) {
        onProgress(total <= 0 ? 0 : (count / total).clamp(0, 1).toDouble());
      },
      onComplete: (response) {
        if (!completer.isCompleted) {
          if (response.statusCode >= 200 && response.statusCode < 300) {
            completer.complete();
          } else {
            completer.completeError(
              StateError(
                'Video upload failed with status ${response.statusCode}.',
              ),
            );
          }
        }
      },
      onTimeout: () {
        if (!completer.isCompleted) {
          completer.completeError(TimeoutException('Video upload timed out.'));
        }
      },
      onError: (error) {
        if (!completer.isCompleted) {
          completer.completeError(StateError(error.toString()));
        }
      },
    );
    await completer.future;
    return _normalizeUploadedPath(objectName, userId);
  }

  void _validateCaptionTracks({
    required String format,
    required List<XFile> mediaFiles,
    required List<List<SocialCaptionCue>> captionTracks,
  }) {
    if (captionTracks.length > mediaFiles.length) {
      throw ArgumentError('Subtitle tracks must match the selected media.');
    }

    for (var index = 0; index < captionTracks.length; index++) {
      final cues = captionTracks[index];
      if (cues.isEmpty) continue;
      if ((format != 'reel' && format != 'video') ||
          !_isVideo(mediaFiles[index])) {
        throw ArgumentError('Timed subtitles are only supported on Reels.');
      }
      if (cues.length > 250) {
        throw ArgumentError('A Reel can contain up to 250 subtitle cues.');
      }

      var previousEnd = -1;
      for (final cue in cues) {
        final text = cue.text.trim();
        if (cue.startMs < 0 ||
            cue.endMs <= cue.startMs ||
            cue.startMs < previousEnd ||
            text.isEmpty ||
            text.length > 300) {
          throw ArgumentError(
            'Subtitle cues must be valid, ordered and non-overlapping.',
          );
        }
        previousEnd = cue.endMs;
      }
    }
  }

  bool _isVideo(XFile file) {
    final mime = file.mimeType?.toLowerCase() ?? '';
    final name = file.name.toLowerCase();
    return mime.startsWith('video/') ||
        name.endsWith('.mp4') ||
        name.endsWith('.mov') ||
        name.endsWith('.webm');
  }

  String _mimeTypeFromName(String fileName) {
    final name = fileName.toLowerCase();
    if (name.endsWith('.png')) return 'image/png';
    if (name.endsWith('.webp')) return 'image/webp';
    if (name.endsWith('.gif')) return 'image/gif';
    if (name.endsWith('.mp4')) return 'video/mp4';
    if (name.endsWith('.mov')) return 'video/quicktime';
    if (name.endsWith('.webm')) return 'video/webm';
    return 'image/jpeg';
  }

  String _extensionFromName(String fileName, String mimeType) {
    final name = fileName.trim();
    final dot = name.lastIndexOf('.');
    if (dot >= 0 && dot < name.length - 1) {
      final extension = name.substring(dot + 1).toLowerCase();
      if (RegExp(r'^[a-z0-9]{2,5}$').hasMatch(extension)) return extension;
    }
    return switch (mimeType) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      'image/gif' => 'gif',
      'video/mp4' => 'mp4',
      'video/quicktime' => 'mov',
      'video/webm' => 'webm',
      _ => 'jpg',
    };
  }

  String? _trimToNull(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}
