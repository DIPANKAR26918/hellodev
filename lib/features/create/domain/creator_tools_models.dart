import '../../social/domain/social_models.dart';

class CreatorTopic {
  const CreatorTopic({
    required this.id,
    required this.slug,
    required this.label,
    this.sortOrder = 0,
    this.isFollowed = false,
  });

  final String id;
  final String slug;
  final String label;
  final int sortOrder;
  final bool isFollowed;

  factory CreatorTopic.fromMap(Map<String, dynamic> map) => CreatorTopic(
    id: map['id'] as String,
    slug: map['slug'] as String,
    label: map['label'] as String,
    sortOrder: map['sort_order'] as int? ?? 0,
    isFollowed: map['is_followed'] as bool? ?? false,
  );
}

class CreatorDraftMedia {
  const CreatorDraftMedia({
    required this.storagePath,
    required this.mediaType,
    this.thumbnailPath,
    this.altText = '',
    this.transcript = '',
    this.captionTracks = const <SocialCaptionCue>[],
    this.durationSeconds,
    this.sortOrder = 0,
    this.url,
    this.thumbnailUrl,
  });

  final String storagePath;
  final String mediaType;
  final String? thumbnailPath;
  final String altText;
  final String transcript;
  final List<SocialCaptionCue> captionTracks;
  final double? durationSeconds;
  final int sortOrder;
  final String? url;
  final String? thumbnailUrl;

  factory CreatorDraftMedia.fromMap(Map<String, dynamic> map) =>
      CreatorDraftMedia(
        storagePath: map['storage_path'] as String,
        mediaType: map['media_type'] as String? ?? 'image',
        thumbnailPath: map['thumbnail_path'] as String?,
        altText: map['alt_text'] as String? ?? '',
        transcript: map['transcript'] as String? ?? '',
        captionTracks: SocialCaptionCue.parseList(map['caption_tracks']),
        durationSeconds: (map['duration_seconds'] as num?)?.toDouble(),
        sortOrder: map['sort_order'] as int? ?? 0,
        url: map['url'] as String?,
        thumbnailUrl: map['thumbnail_url'] as String?,
      );

  Map<String, dynamic> toJson() => {
    'storage_path': storagePath,
    'media_type': mediaType,
    'thumbnail_path': thumbnailPath,
    'alt_text': altText.trim(),
    'transcript': transcript.trim(),
    'caption_tracks': captionTracks.map((cue) => cue.toJson()).toList(),
    'duration_seconds': durationSeconds,
    'sort_order': sortOrder,
  };
}

class CreatorDraft {
  const CreatorDraft({
    required this.id,
    required this.authorId,
    required this.postType,
    required this.postFormat,
    required this.title,
    required this.body,
    required this.repositoryUrl,
    required this.projectUrl,
    required this.techStack,
    required this.topicSlugs,
    required this.visibility,
    required this.media,
    required this.status,
    required this.scheduledAt,
    required this.publishedPostId,
    required this.attemptCount,
    required this.lastError,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String authorId;
  final String postType;
  final String postFormat;
  final String? title;
  final String body;
  final String? repositoryUrl;
  final String? projectUrl;
  final List<String> techStack;
  final List<String> topicSlugs;
  final String visibility;
  final List<CreatorDraftMedia> media;
  final String status;
  final DateTime? scheduledAt;
  final String? publishedPostId;
  final int attemptCount;
  final String? lastError;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isScheduled => status == 'scheduled';
  bool get isPublished => status == 'published';
  bool get isFailed => status == 'failed';

  factory CreatorDraft.fromMap(Map<String, dynamic> map) {
    final rawMedia = map['media'];
    final media = rawMedia is List
        ? rawMedia
              .whereType<Map<String, dynamic>>()
              .map(
                (item) =>
                    CreatorDraftMedia.fromMap(Map<String, dynamic>.from(item)),
              )
              .toList(growable: false)
        : const <CreatorDraftMedia>[];

    List<String> stringList(Object? value) => value is List
        ? value.map((item) => item.toString()).toList(growable: false)
        : const <String>[];

    return CreatorDraft(
      id: map['id'] as String,
      authorId: map['author_id'] as String,
      postType: map['post_type'] as String? ?? 'project_showcase',
      postFormat: map['post_format'] as String? ?? 'post',
      title: map['title'] as String?,
      body: map['body'] as String? ?? '',
      repositoryUrl: map['repository_url'] as String?,
      projectUrl: map['project_url'] as String?,
      techStack: stringList(map['tech_stack']),
      topicSlugs: stringList(map['topic_slugs']),
      visibility: map['visibility'] as String? ?? 'public',
      media: media,
      status: map['status'] as String? ?? 'draft',
      scheduledAt: DateTime.tryParse(
        map['scheduled_at'] as String? ?? '',
      )?.toLocal(),
      publishedPostId: map['published_post_id'] as String?,
      attemptCount: map['attempt_count'] as int? ?? 0,
      lastError: map['last_error'] as String?,
      createdAt: DateTime.tryParse(
        map['created_at'] as String? ?? '',
      )?.toLocal(),
      updatedAt: DateTime.tryParse(
        map['updated_at'] as String? ?? '',
      )?.toLocal(),
    );
  }
}

class CreatorDayAnalytics {
  const CreatorDayAnalytics({
    required this.day,
    required this.posts,
    required this.likes,
    required this.comments,
    required this.reposts,
  });

  final DateTime day;
  final int posts;
  final int likes;
  final int comments;
  final int reposts;

  factory CreatorDayAnalytics.fromMap(Map<String, dynamic> map) =>
      CreatorDayAnalytics(
        day: DateTime.tryParse(map['day'] as String? ?? '') ?? DateTime.now(),
        posts: map['posts'] as int? ?? 0,
        likes: map['likes'] as int? ?? 0,
        comments: map['comments'] as int? ?? 0,
        reposts: map['reposts'] as int? ?? 0,
      );
}

class CreatorAnalytics {
  const CreatorAnalytics({
    required this.publishedPosts,
    required this.likes,
    required this.comments,
    required this.reposts,
    required this.lastSevenDays,
  });

  final int publishedPosts;
  final int likes;
  final int comments;
  final int reposts;
  final List<CreatorDayAnalytics> lastSevenDays;

  factory CreatorAnalytics.fromMap(Map<String, dynamic> map) {
    final rawDays = map['last_7_days'];
    final days = rawDays is List
        ? rawDays
              .whereType<Map<String, dynamic>>()
              .map(
                (item) => CreatorDayAnalytics.fromMap(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <CreatorDayAnalytics>[];

    return CreatorAnalytics(
      publishedPosts: map['published_posts'] as int? ?? 0,
      likes: map['likes'] as int? ?? 0,
      comments: map['comments'] as int? ?? 0,
      reposts: map['reposts'] as int? ?? 0,
      lastSevenDays: days,
    );
  }
}
