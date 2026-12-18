import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../../app/router/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../application/social_providers.dart';
import '../application/trust_safety_providers.dart';
import '../domain/social_models.dart';

class StoriesStrip extends ConsumerWidget {
  const StoriesStrip({required this.stories, super.key});

  final List<SocialStory> stories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUserId = ref.watch(socialRepositoryProvider)?.currentUserId;
    final grouped = <String, List<SocialStory>>{};
    for (final story in stories) {
      if (story.authorId == currentUserId) continue;
      grouped.putIfAbsent(story.authorId, () => []).add(story);
    }

    return SizedBox(
      height: 104,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 3, 16, 7),
        children: [
          _StoryTile(
            label: 'You',
            imageUrl: null,
            initial: '+',
            viewed: true,
            isOwnStory: true,
            onTap: () => context.push('${AppRoutes.create}?mode=story'),
          ),
          for (final entry in grouped.entries) ...[
            const SizedBox(width: 15),
            Builder(
              builder: (context) {
                final items = entry.value;
                final unseen = items.where((story) => !story.isViewed);
                final selected = unseen.isNotEmpty ? unseen.first : items.last;
                return _StoryTile(
                  label: selected.authorDisplayName,
                  imageUrl: selected.authorAvatarUrl,
                  initial: _initial(selected.authorDisplayName),
                  viewed: items.every((story) => story.isViewed),
                  onTap: () async {
                    await context.push(AppRoutes.storyViewerPath(selected.id));
                    if (context.mounted) ref.invalidate(storiesProvider);
                  },
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _StoryTile extends StatelessWidget {
  const _StoryTile({
    required this.label,
    required this.imageUrl,
    required this.initial,
    required this.viewed,
    required this.onTap,
    this.isOwnStory = false,
  });

  final String label;
  final String? imageUrl;
  final String initial;
  final bool viewed;
  final bool isOwnStory;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ringColors = viewed
        ? [colors.outlineVariant, colors.outlineVariant]
        : const [AppColors.brand, AppColors.accent, AppColors.brandDark];

    return SizedBox(
      width: 68,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: ringColors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colors.surface,
                ),
                child: ClipOval(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (imageUrl != null && imageUrl!.isNotEmpty)
                        Image.network(
                          imageUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              _avatarFallback(colors),
                        )
                      else
                        _avatarFallback(colors),
                      if (isOwnStory)
                        Align(
                          alignment: Alignment.bottomRight,
                          child: Container(
                            width: 21,
                            height: 21,
                            decoration: BoxDecoration(
                              color: colors.primary,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: colors.surface,
                                width: 2,
                              ),
                            ),
                            child: const Icon(
                              Icons.add_rounded,
                              color: Colors.white,
                              size: 15,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.onSurface,
                fontWeight: isOwnStory ? FontWeight.w500 : FontWeight.w700,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avatarFallback(ColorScheme colors) {
    return ColoredBox(
      color: colors.primaryContainer,
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            color: colors.onPrimaryContainer,
            fontWeight: FontWeight.w900,
            fontSize: 20,
          ),
        ),
      ),
    );
  }
}

class SocialPostCard extends ConsumerStatefulWidget {
  const SocialPostCard({
    required this.post,
    required this.isOwnPost,
    this.compact = false,
    super.key,
  });

  final SocialPost post;
  final bool isOwnPost;
  final bool compact;

  @override
  ConsumerState<SocialPostCard> createState() => _SocialPostCardState();
}

class _SocialPostCardState extends ConsumerState<SocialPostCard> {
  late bool _liked = widget.post.isLiked;
  late bool _saved = widget.post.isSaved;
  late bool _following = widget.post.isFollowing;
  late bool _reposted = widget.post.isReposted;
  late int _likes = widget.post.likesCount;
  late int _reposts = widget.post.repostsCount;
  String? _followState;
  bool _liking = false;
  bool _saving = false;
  bool _reposting = false;
  bool _followingBusy = false;
  bool _captionExpanded = false;

  @override
  void didUpdateWidget(covariant SocialPostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id != widget.post.id ||
        oldWidget.post.likesCount != widget.post.likesCount ||
        oldWidget.post.isLiked != widget.post.isLiked ||
        oldWidget.post.isSaved != widget.post.isSaved ||
        oldWidget.post.isFollowing != widget.post.isFollowing ||
        oldWidget.post.isReposted != widget.post.isReposted ||
        oldWidget.post.repostsCount != widget.post.repostsCount) {
      _liked = widget.post.isLiked;
      _saved = widget.post.isSaved;
      _following = widget.post.isFollowing;
      _reposted = widget.post.isReposted;
      _likes = widget.post.likesCount;
      _reposts = widget.post.repostsCount;
      if (oldWidget.post.id != widget.post.id) {
        _captionExpanded = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final post = widget.post;

    return Container(
      margin: EdgeInsets.only(bottom: widget.compact ? 12 : 16),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.72),
        ),
        borderRadius: BorderRadius.circular(widget.compact ? 16 : 18),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: widget.compact
                ? const EdgeInsets.fromLTRB(12, 11, 6, 9)
                : const EdgeInsets.fromLTRB(14, 13, 8, 12),
            child: Row(
              children: [
                AuthorAvatar(
                  name: post.authorDisplayName,
                  imageUrl: post.authorAvatarUrl,
                  radius: widget.compact ? 20 : 19,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.authorDisplayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '@${post.authorUsername} · ${_relativeTime(post.createdAt)}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!widget.isOwnPost)
                  Tooltip(
                    message:
                        _followState ?? (_following ? 'Following' : 'Follow'),
                    child: IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: _followingBusy ? null : _follow,
                      icon: Icon(
                        _following
                            ? Icons.check_rounded
                            : Icons.person_add_alt_1_rounded,
                        color: _following
                            ? colors.primary
                            : colors.onSurfaceVariant,
                        size: 20,
                      ),
                    ),
                  ),
                PopupMenuButton<String>(
                  tooltip: 'Post options',
                  onSelected: _handleMenu,
                  itemBuilder: (context) => [
                    if (!widget.isOwnPost)
                      const PopupMenuItem(
                        value: 'not_interested',
                        child: Text('Not interested'),
                      ),
                    if (!widget.isOwnPost)
                      const PopupMenuItem(
                        value: 'report',
                        child: Text('Report post'),
                      ),
                    if (!widget.isOwnPost)
                      PopupMenuItem(
                        value: 'mute',
                        child: Text('Mute @${post.authorUsername}'),
                      ),
                    if (!widget.isOwnPost)
                      PopupMenuItem(
                        value: 'block',
                        child: Text('Block @${post.authorUsername}'),
                      ),
                    const PopupMenuItem(
                      value: 'copy',
                      child: Text('Copy post reference'),
                    ),
                  ],
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: widget.compact
                ? const EdgeInsets.fromLTRB(14, 0, 14, 7)
                : const EdgeInsets.fromLTRB(15, 0, 15, 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: _PostTypeChip(postType: post.postType),
            ),
          ),
          if (post.title != null && post.title!.trim().isNotEmpty)
            Padding(
              padding: widget.compact
                  ? const EdgeInsets.fromLTRB(14, 0, 14, 6)
                  : const EdgeInsets.fromLTRB(15, 0, 15, 8),
              child: Text(
                post.title!,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          if (post.caption.trim().isNotEmpty)
            Padding(
              padding: widget.compact
                  ? const EdgeInsets.fromLTRB(14, 0, 14, 9)
                  : const EdgeInsets.fromLTRB(15, 0, 15, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    post.caption,
                    maxLines: widget.compact && !_captionExpanded ? 3 : null,
                    overflow: widget.compact && !_captionExpanded
                        ? TextOverflow.ellipsis
                        : TextOverflow.visible,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.42,
                      fontSize: widget.compact ? 13.5 : null,
                    ),
                  ),
                  if (widget.compact && post.caption.length > 150)
                    TextButton(
                      onPressed: () => setState(
                        () => _captionExpanded = !_captionExpanded,
                      ),
                      style: TextButton.styleFrom(
                        minimumSize: Size.zero,
                        padding: const EdgeInsets.only(top: 4),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(_captionExpanded ? 'less' : 'more'),
                    ),
                ],
              ),
            ),
          if (post.topics.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 0, 15, 10),
              child: Wrap(
                spacing: 9,
                runSpacing: 4,
                children: [
                  for (final topic in post.topics.take(
                    widget.compact ? 2 : 3,
                  ))
                    Text(
                      '#$topic',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (post.topics.length > (widget.compact ? 2 : 3))
                    Text(
                      '+${post.topics.length - (widget.compact ? 2 : 3)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          if (post.media.isNotEmpty)
            _PostMediaGallery(
              media: post.media,
              onOpenVideo: () =>
                  context.push('${AppRoutes.reels}?postId=${post.id}'),
            ),
          Padding(
            padding: widget.compact
                ? const EdgeInsets.fromLTRB(10, 5, 10, 8)
                : const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: Row(
              children: [
                _EngagementButton(
                  icon: _liked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  label: _likes == 0 ? '' : _formatCount(_likes),
                  tooltip: _liked ? 'Unlike' : 'Like',
                  active: _liked,
                  activeColor: const Color(0xFFE84A72),
                  onTap: _liking ? null : _toggleLike,
                ),
                SizedBox(width: widget.compact ? 16 : 22),
                _EngagementButton(
                  icon: Icons.mode_comment_outlined,
                  label: post.commentsCount == 0
                      ? ''
                      : _formatCount(post.commentsCount),
                  tooltip: 'Comments',
                  onTap: _openComments,
                ),
                SizedBox(width: widget.compact ? 16 : 22),
                _EngagementButton(
                  icon: Icons.repeat_rounded,
                  label: _reposts == 0 ? '' : _formatCount(_reposts),
                  tooltip: _reposted ? 'Undo repost' : 'Repost',
                  active: _reposted,
                  onTap: _reposting ? null : _toggleRepost,
                ),
                const Spacer(),
                IconButton(
                  tooltip: _saved ? 'Unsave post' : 'Save post',
                  visualDensity: VisualDensity.compact,
                  onPressed: _saving ? null : _toggleSave,
                  icon: Icon(
                    _saved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    color: _saved ? colors.primary : colors.onSurfaceVariant,
                  ),
                ),
                IconButton(
                  tooltip: 'Copy post reference',
                  visualDensity: VisualDensity.compact,
                  onPressed: _copyReference,
                  icon: Icon(
                    Icons.send_outlined,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleLike() async {
    if (_liking) return;
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) return;
    final wasLiked = _liked;
    setState(() {
      _liking = true;
      _liked = !wasLiked;
      _likes = (_likes + (wasLiked ? -1 : 1)).clamp(0, 1 << 30).toInt();
    });
    try {
      await repository.toggleLike(widget.post.id, currentlyLiked: wasLiked);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _liked = wasLiked;
        _likes = widget.post.likesCount;
      });
      _showMessage('Could not update like. Try again.');
    } finally {
      if (mounted) setState(() => _liking = false);
    }
  }

  Future<void> _toggleSave() async {
    if (_saving) return;
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) return;
    final wasSaved = _saved;
    setState(() {
      _saving = true;
      _saved = !wasSaved;
    });
    try {
      await repository.toggleSave(widget.post.id, currentlySaved: wasSaved);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saved = wasSaved);
      _showMessage('Could not update saved posts.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggleRepost() async {
    if (_reposting) return;
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) return;
    final wasReposted = _reposted;
    setState(() {
      _reposting = true;
      _reposted = !wasReposted;
      _reposts = (_reposts + (wasReposted ? -1 : 1)).clamp(0, 1 << 30).toInt();
    });
    try {
      await repository.toggleRepost(
        widget.post.id,
        currentlyReposted: wasReposted,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _reposted = wasReposted;
        _reposts = widget.post.repostsCount;
      });
      _showMessage('Could not repost this update.');
    } finally {
      if (mounted) setState(() => _reposting = false);
    }
  }

  Future<void> _follow() async {
    if (_followingBusy) return;
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null || widget.isOwnPost) return;
    final wasFollowing = _following;
    setState(() {
      _followingBusy = true;
      _following = !wasFollowing;
      _followState = _following ? 'Following' : null;
    });
    try {
      final state = await repository.toggleFollow(widget.post.authorId);
      if (!mounted) return;
      setState(() {
        _following = state == 'accepted';
        _followState = state == 'pending' ? 'Requested' : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _following = wasFollowing;
        _followState = null;
      });
      _showMessage('Could not update follow status.');
    } finally {
      if (mounted) setState(() => _followingBusy = false);
    }
  }

  Future<void> _openComments() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CommentsSheet(postId: widget.post.id),
    );
    ref.invalidate(homeFeedProvider(false));
    ref.invalidate(homeFeedProvider(true));
    ref.invalidate(reelsFeedProvider);
    ref.invalidate(popularReelsProvider);
  }

  Future<void> _handleMenu(String value) async {
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) return;
    if (value == 'copy') {
      await _copyReference();
      return;
    }
    if (value == 'not_interested') {
      try {
        await repository.markNotInterested(widget.post.id);
        ref.invalidate(recommendedFeedProvider);
        ref.invalidate(latestFeedProvider);
        ref.invalidate(homeFeedProvider(false));
        ref.invalidate(homeFeedProvider(true));
        ref.invalidate(reelsFeedProvider);
        ref.invalidate(popularReelsProvider);
        _showMessage('This post will no longer appear in your feeds.');
      } catch (_) {
        _showMessage('Could not update your feed preferences.');
      }
      return;
    }
    if (value == 'mute') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Mute @${widget.post.authorUsername}?'),
          content: const Text(
            'Their posts, Reels, Stories and comments will be hidden from your view. They will not be notified.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Mute'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        await ref
            .read(trustSafetyRepositoryProvider)!
            .muteAccount(widget.post.authorId);
        ref.invalidate(homeFeedProvider(false));
        ref.invalidate(homeFeedProvider(true));
        ref.invalidate(storiesProvider);
        _showMessage('Account muted.');
      } catch (_) {
        _showMessage('Could not mute this account.');
      }
      return;
    }
    if (value == 'report') {
      final reason = await showModalBottomSheet<String>(
        context: context,
        builder: (context) => const _ReportReasonSheet(),
      );
      if (reason == null || !mounted) return;
      try {
        await ref
            .read(trustSafetyRepositoryProvider)!
            .submitContentReport(
              targetType: 'post',
              targetId: widget.post.id,
              reason: reason,
            );
        _showMessage(
          'Report submitted. Thanks for helping keep HelloDev safe.',
        );
      } catch (_) {
        _showMessage('The report could not be submitted.');
      }
    } else if (value == 'block') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Block @${widget.post.authorUsername}?'),
          content: const Text(
            'Their posts and stories will no longer appear for you. You can unblock them later from account settings.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Block'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        await repository.blockUser(widget.post.authorId);
        ref.invalidate(homeFeedProvider(false));
        ref.invalidate(homeFeedProvider(true));
        ref.invalidate(storiesProvider);
        _showMessage('Account blocked.');
      } catch (_) {
        _showMessage('Could not block this account.');
      }
    }
  }

  Future<void> _copyReference() async {
    await Clipboard.setData(
      ClipboardData(
        text: 'HelloDev post: ${widget.post.id}\n${widget.post.caption}',
      ),
    );
    if (mounted) _showMessage('Post reference copied.');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _PostMediaGallery extends StatefulWidget {
  const _PostMediaGallery({required this.media, required this.onOpenVideo});

  final List<SocialMediaItem> media;
  final VoidCallback onOpenVideo;

  @override
  State<_PostMediaGallery> createState() => _PostMediaGalleryState();
}

class _PostMediaGalleryState extends State<_PostMediaGallery> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final activeIndex = _index.clamp(0, widget.media.length - 1).toInt();
    final activeMedia = widget.media[activeIndex];
    final aspectRatio =
        activeMedia.width != null &&
            activeMedia.height != null &&
            activeMedia.width! > 0 &&
            activeMedia.height! > 0
        ? (activeMedia.width! / activeMedia.height!).clamp(0.8, 1.6).toDouble()
        : 4 / 3;

    return Column(
      children: [
        AspectRatio(
          aspectRatio: aspectRatio,
          child: PageView.builder(
            itemCount: widget.media.length,
            onPageChanged: (index) => setState(() => _index = index),
            itemBuilder: (context, index) {
              final media = widget.media[index];
              if (media.mediaType == SocialMediaType.video) {
                return _VideoPreview(media: media, onTap: widget.onOpenVideo);
              }
              return GestureDetector(
                onTap: () => _showImage(context, media.url, media.altText),
                child: Image.network(
                  media.url,
                  semanticLabel: media.altText,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  errorBuilder: (context, error, stackTrace) =>
                      _mediaError(colors),
                ),
              );
            },
          ),
        ),
        if (widget.media.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < widget.media.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: i == _index ? 16 : 5,
                    height: 5,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: i == _index
                          ? colors.primary
                          : colors.outlineVariant,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  void _showImage(BuildContext context, String url, String? semanticLabel) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: Image.network(
                  url,
                  semanticLabel: semanticLabel,
                  fit: BoxFit.contain,
                ),
              ),
            ),
            Positioned(
              top: 24,
              right: 18,
              child: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mediaError(ColorScheme colors) {
    return ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _VideoPreview extends StatefulWidget {
  const _VideoPreview({required this.media, required this.onTap});

  final SocialMediaItem media;
  final VoidCallback onTap;

  @override
  State<_VideoPreview> createState() => _VideoPreviewState();
}

class _VideoPreviewState extends State<_VideoPreview> {
  late final VideoPlayerController _controller;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.media.url));
    _controller
        .initialize()
        .then((_) {
          if (mounted) setState(() => _ready = true);
        })
        .catchError((Object _) {});
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: Colors.black,
            child: _ready
                ? Semantics(
                    label: widget.media.transcript?.isNotEmpty == true
                        ? widget.media.transcript
                        : 'Video content. ${widget.media.altText ?? ''}',
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: _controller.value.size.width,
                        height: _controller.value.size.height,
                        child: VideoPlayer(_controller),
                      ),
                    ),
                  )
                : widget.media.thumbnailUrl != null
                ? Image.network(
                    widget.media.thumbnailUrl!,
                    fit: BoxFit.cover,
                    semanticLabel: widget.media.altText,
                  )
                : const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  ),
          ),
          Center(
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.52),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.7)),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 35,
              ),
            ),
          ),
          const Positioned(
            left: 12,
            bottom: 12,
            child: Row(
              children: [
                Icon(
                  Icons.play_circle_outline_rounded,
                  color: Colors.white,
                  size: 17,
                ),
                SizedBox(width: 5),
                Text(
                  'Watch reel',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CommentsSheet extends ConsumerStatefulWidget {
  const CommentsSheet({required this.postId, super.key});

  final String postId;

  @override
  ConsumerState<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends ConsumerState<CommentsSheet> {
  final _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final comments = ref.watch(postCommentsProvider(widget.postId));
    final colors = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      top: false,
      child: Container(
        height: MediaQuery.sizeOf(context).height * 0.78,
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 11),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: colors.outlineVariant,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 15, 18, 13),
              child: Row(
                children: [
                  Text(
                    'Comments',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colors.outlineVariant),
            Expanded(
              child: comments.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stackTrace) => Center(
                  child: Text(
                    'Could not load comments.',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ),
                data: (items) {
                  final currentUserId = ref
                      .read(socialRepositoryProvider)
                      ?.currentUserId;
                  if (items.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(25),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.mode_comment_outlined,
                              size: 34,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(height: 12),
                            const Text('Start the conversation.'),
                            const SizedBox(height: 4),
                            Text(
                              'Be the first to share a thoughtful response.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
                    itemCount: items.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 17),
                    itemBuilder: (context, index) {
                      final comment = items[index];
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AuthorAvatar(
                            name: comment.authorDisplayName,
                            imageUrl: comment.authorAvatarUrl,
                            radius: 16,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        comment.authorDisplayName,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _relativeTime(comment.createdAt),
                                      style: TextStyle(
                                        color: colors.onSurfaceVariant,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(comment.body),
                              ],
                            ),
                          ),
                          if (comment.authorId != currentUserId)
                            PopupMenuButton<String>(
                              tooltip: 'Comment options',
                              onSelected: (value) {
                                if (value == 'report') {
                                  _reportComment(comment.id);
                                }
                              },
                              itemBuilder: (context) => const [
                                PopupMenuItem(
                                  value: 'report',
                                  child: Text('Report comment'),
                                ),
                              ],
                            ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(14, 10, 14, 12 + bottomInset),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1000,
                      decoration: const InputDecoration(
                        counterText: '',
                        hintText: 'Add a comment…',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.arrow_upward_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _reportComment(String commentId) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => const _ReportReasonSheet(),
    );
    if (reason == null || !mounted) return;
    try {
      await ref
          .read(trustSafetyRepositoryProvider)!
          .submitContentReport(
            targetType: 'comment',
            targetId: commentId,
            reason: reason,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Comment report submitted.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not report this comment.')),
        );
      }
    }
  }

  Future<void> _send() async {
    final body = _controller.text.trim();
    if (body.isEmpty) return;
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) return;

    setState(() => _sending = true);
    try {
      await repository.addComment(widget.postId, body);
      _controller.clear();
      ref.invalidate(postCommentsProvider(widget.postId));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not publish your comment.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }
}

class _ReportReasonSheet extends StatelessWidget {
  const _ReportReasonSheet();

  static const _reasons = [
    ('spam', 'Spam or misleading'),
    ('harassment', 'Harassment or bullying'),
    ('hate', 'Hateful content'),
    ('misinformation', 'False information'),
    ('copyright', 'Copyright concern'),
    ('threats', 'Threats or violence'),
    ('self_harm', 'Self-harm concern'),
    ('privacy', 'Privacy violation'),
    ('impersonation', 'Impersonation'),
    ('child_safety', 'Child safety concern'),
    ('other', 'Something else'),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Report content',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              'Choose the reason that best describes the issue.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            for (final reason in _reasons)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(reason.$2),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pop(context, reason.$1),
              ),
          ],
        ),
      ),
    );
  }
}

class _PostTypeChip extends StatelessWidget {
  const _PostTypeChip({required this.postType});

  final String postType;

  @override
  Widget build(BuildContext context) {
    final (label, icon) = switch (postType) {
      'build_log' => ('Build log', Icons.terminal_rounded),
      'technical_discussion' => ('Discussion', Icons.forum_outlined),
      'collaboration_request' => ('Collaboration', Icons.handshake_outlined),
      _ => ('Project showcase', Icons.rocket_launch_outlined),
    };
    final colors = Theme.of(context).colorScheme;

    return Tooltip(
      message: label,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: colors.primaryContainer,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(icon, size: 16, color: colors.onPrimaryContainer),
      ),
    );
  }
}

class _EngagementButton extends StatelessWidget {
  const _EngagementButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.activeColor,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback? onTap;
  final bool active;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: label.isEmpty ? tooltip : '$tooltip, $label',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 21,
                  color: active
                      ? (activeColor ?? colors.primary)
                      : colors.onSurfaceVariant,
                ),
                if (label.isNotEmpty) ...[
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: active
                          ? colors.onSurface
                          : colors.onSurfaceVariant,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AuthorAvatar extends StatelessWidget {
  const AuthorAvatar({
    required this.name,
    required this.imageUrl,
    this.radius = 20,
    super.key,
  });

  final String name;
  final String? imageUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final initial = _initial(name);

    if (imageUrl != null && imageUrl!.isNotEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: colors.primaryContainer,
        foregroundImage: NetworkImage(imageUrl!),
        onForegroundImageError: (error, stackTrace) {},
        child: Text(initial),
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: colors.primaryContainer,
      foregroundColor: colors.onPrimaryContainer,
      child: Text(initial, style: const TextStyle(fontWeight: FontWeight.w900)),
    );
  }
}

String _initial(String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? 'D' : trimmed.substring(0, 1).toUpperCase();
}

String _relativeTime(DateTime date) {
  final difference = DateTime.now().difference(date);
  if (difference.isNegative || difference.inMinutes < 1) return 'now';
  if (difference.inMinutes < 60) return '${difference.inMinutes}m';
  if (difference.inHours < 24) return '${difference.inHours}h';
  if (difference.inDays < 7) return '${difference.inDays}d';
  return '${date.day}/${date.month}';
}

String _formatCount(int value) {
  if (value < 1000) return '$value';
  if (value < 1000000) {
    final scaled = value / 1000;
    return '${scaled.toStringAsFixed(scaled >= 10 ? 0 : 1)}K';
  }
  final scaled = value / 1000000;
  return '${scaled.toStringAsFixed(scaled >= 10 ? 0 : 1)}M';
}
