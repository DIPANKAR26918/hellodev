enum SocialMediaType { image, video }

/// A single time-coded subtitle cue. Times are milliseconds from the start
/// of the published video, not from the original source before trimming.
class SocialCaptionCue {
  const SocialCaptionCue({
    required this.startMs,
    required this.endMs,
    required this.text,
  });

  final int startMs;
  final int endMs;
  final String text;

  factory SocialCaptionCue.fromMap(Map<String, dynamic> map) {
    final start = map['start_ms'];
    final end = map['end_ms'];
    final text = map['text'];
    if (start is! num || end is! num || text is! String) {
      throw const FormatException('Invalid subtitle cue.');
    }
    final cue = SocialCaptionCue(
      startMs: start.toInt(),
      endMs: end.toInt(),
      text: text.trim(),
    );
    if (start != cue.startMs ||
        end != cue.endMs ||
        cue.startMs < 0 ||
        cue.endMs <= cue.startMs ||
        cue.text.isEmpty ||
        cue.text.length > 300) {
      throw const FormatException('Invalid subtitle cue.');
    }
    return cue;
  }

  Map<String, Object> toJson() => {
    'start_ms': startMs,
    'end_ms': endMs,
    'text': text.trim(),
  };

  static List<SocialCaptionCue> parseList(Object? value) {
    if (value is! List || value.length > 250) return const [];
    final cues = <SocialCaptionCue>[];
    var previousEnd = -1;
    for (final item in value) {
      if (item is! Map) return const [];
      try {
        final cue = SocialCaptionCue.fromMap(Map<String, dynamic>.from(item));
        if (cue.startMs < previousEnd) return const [];
        cues.add(cue);
        previousEnd = cue.endMs;
      } on FormatException {
        return const [];
      }
    }
    return cues;
  }

  static List<SocialCaptionCue> trimToRange(
    Iterable<SocialCaptionCue> source, {
    required int startMs,
    required int endMs,
  }) {
    final trimmed = <SocialCaptionCue>[];
    for (final cue in source) {
      final start = cue.startMs > startMs ? cue.startMs : startMs;
      final end = cue.endMs < endMs ? cue.endMs : endMs;
      if (end <= start) continue;
      trimmed.add(
        SocialCaptionCue(
          startMs: start - startMs,
          endMs: end - startMs,
          text: cue.text,
        ),
      );
    }
    return trimmed;
  }
}

enum SocialPostFormat { post, reel, video }

class SocialMediaItem {
  const SocialMediaItem({
    required this.id,
    required this.storagePath,
    required this.mediaType,
    required this.url,
    this.thumbnailUrl,
    this.width,
    this.height,
    this.durationSeconds,
    this.altText,
    this.transcript,
    this.captionTracks = const <SocialCaptionCue>[],
  });

  final String id;
  final String storagePath;
  final SocialMediaType mediaType;
  final String url;
  final String? thumbnailUrl;
  final int? width;
  final int? height;
  final double? durationSeconds;
  final String? altText;
  final String? transcript;
  final List<SocialCaptionCue> captionTracks;

  factory SocialMediaItem.fromMap(
    Map<String, dynamic> map, {
    required String url,
    String? thumbnailUrl,
  }) {
    return SocialMediaItem(
      id: map['id'] as String,
      storagePath: map['storage_path'] as String,
      mediaType: map['media_type'] == 'video'
          ? SocialMediaType.video
          : SocialMediaType.image,
      url: url,
      thumbnailUrl: thumbnailUrl,
      width: map['width'] as int?,
      height: map['height'] as int?,
      durationSeconds: (map['duration_seconds'] as num?)?.toDouble(),
      altText: map['alt_text'] as String?,
      transcript: map['transcript'] as String?,
      captionTracks: SocialCaptionCue.parseList(map['caption_tracks']),
    );
  }
}

class SocialPost {
  const SocialPost({
    required this.id,
    required this.authorId,
    required this.authorUsername,
    required this.authorDisplayName,
    required this.authorAvatarUrl,
    required this.format,
    required this.postType,
    required this.title,
    required this.caption,
    required this.media,
    required this.likesCount,
    required this.commentsCount,
    required this.repostsCount,
    required this.viewsCount,
    required this.isLiked,
    required this.isSaved,
    required this.isReposted,
    required this.isFollowing,
    required this.createdAt,
    this.repositoryUrl,
    this.projectUrl,
    this.techStack = const <String>[],
    this.topics = const <String>[],
    this.topicSlugs = const <String>[],
    this.commentsEnabled = true,
  });

  final String id;
  final String authorId;
  final String authorUsername;
  final String authorDisplayName;
  final String? authorAvatarUrl;
  final SocialPostFormat format;
  final String postType;
  final String? title;
  final String caption;
  final List<SocialMediaItem> media;
  final int likesCount;
  final int commentsCount;
  final int repostsCount;
  final int viewsCount;
  final bool isLiked;
  final bool isSaved;
  final bool isReposted;
  final bool isFollowing;
  final DateTime createdAt;
  final String? repositoryUrl;
  final String? projectUrl;
  final List<String> techStack;
  final List<String> topics;
  final List<String> topicSlugs;
  final bool commentsEnabled;

  SocialMediaItem? get primaryVideo {
    for (final item in media) {
      if (item.mediaType == SocialMediaType.video) return item;
    }
    return null;
  }

  bool get isVideo => primaryVideo != null;

  bool get isLongVideo =>
      format == SocialPostFormat.video ||
      (primaryVideo?.durationSeconds ?? 0) >= 120;

  bool get isShortReel =>
      format == SocialPostFormat.reel &&
      isVideo &&
      (primaryVideo?.durationSeconds ?? 0) < 120;
}

class SocialStory {
  const SocialStory({
    required this.id,
    required this.authorId,
    required this.authorUsername,
    required this.authorDisplayName,
    required this.authorAvatarUrl,
    required this.mediaType,
    required this.mediaUrl,
    required this.caption,
    required this.createdAt,
    required this.expiresAt,
    required this.isViewed,
  });

  final String id;
  final String authorId;
  final String authorUsername;
  final String authorDisplayName;
  final String? authorAvatarUrl;
  final SocialMediaType mediaType;
  final String mediaUrl;
  final String caption;
  final DateTime createdAt;
  final DateTime expiresAt;
  final bool isViewed;
}

class SocialComment {
  const SocialComment({
    required this.id,
    required this.postId,
    required this.authorId,
    required this.authorUsername,
    required this.authorDisplayName,
    required this.authorAvatarUrl,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String postId;
  final String authorId;
  final String authorUsername;
  final String authorDisplayName;
  final String? authorAvatarUrl;
  final String body;
  final DateTime createdAt;

  factory SocialComment.fromMap(Map<String, dynamic> map) {
    final rawAuthor = map['author'];
    final author = rawAuthor is Map
        ? Map<String, dynamic>.from(rawAuthor)
        : const <String, dynamic>{};

    return SocialComment(
      id: map['id'] as String,
      postId: map['post_id'] as String,
      authorId: map['author_id'] as String,
      authorUsername: (author['username'] as String?) ?? 'developer',
      authorDisplayName: (author['display_name'] as String?) ?? 'Developer',
      authorAvatarUrl: author['avatar_url'] as String?,
      body: map['body'] as String? ?? '',
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
    );
  }
}

class FeedPreferences {
  const FeedPreferences({
    required this.defaultFeedMode,
    required this.experimentVariant,
  });

  final String defaultFeedMode;
  final String experimentVariant;
}

class SocialCreator {
  const SocialCreator({
    required this.id,
    required this.username,
    required this.displayName,
    required this.bio,
    required this.avatarUrl,
    required this.isPrivate,
    required this.isFollowing,
  });

  final String id;
  final String username;
  final String displayName;
  final String bio;
  final String? avatarUrl;
  final bool isPrivate;
  final bool isFollowing;

  factory SocialCreator.fromMap(
    Map<String, dynamic> map, {
    required bool isFollowing,
  }) {
    return SocialCreator(
      id: map['id'] as String,
      username: map['username'] as String? ?? 'developer',
      displayName: map['display_name'] as String? ?? 'Developer',
      bio: map['bio'] as String? ?? '',
      avatarUrl: map['avatar_url'] as String?,
      isPrivate: map['is_private'] as bool? ?? false,
      isFollowing: isFollowing,
    );
  }
}
