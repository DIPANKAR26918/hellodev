import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../../app/router/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../profile/presentation/profile_photo_viewer.dart';
import '../../messaging/application/messaging_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../../profile/domain/developer_profile.dart';
import '../application/social_providers.dart';
import '../application/trust_safety_providers.dart';
import '../data/social_repository.dart';
import '../domain/social_models.dart';

class StoriesStrip extends ConsumerWidget {
  const StoriesStrip({required this.stories, this.profile, super.key});

  final List<SocialStory> stories;
  final DeveloperProfile? profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUserId = ref.watch(socialRepositoryProvider)?.currentUserId;
    final profile = this.profile;

    final ownStories = stories
        .where((story) => story.authorId == currentUserId)
        .toList(growable: false)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final latestOwnStory = ownStories.isEmpty ? null : ownStories.first;

    final grouped = <String, List<SocialStory>>{};
    for (final story in stories) {
      if (story.authorId == currentUserId) continue;
      grouped.putIfAbsent(story.authorId, () => []).add(story);
    }

    // Put stories a developer has not seen first, then the most recently
    // updated creators. This makes the rail useful without adding more UI.
    final orderedGroups = grouped.entries.toList()
      ..sort((a, b) {
        final aHasUnseen = a.value.any((story) => !story.isViewed);
        final bHasUnseen = b.value.any((story) => !story.isViewed);
        if (aHasUnseen != bHasUnseen) return aHasUnseen ? -1 : 1;

        final latestA = a.value
            .map((story) => story.createdAt)
            .reduce((left, right) => left.isAfter(right) ? left : right);
        final latestB = b.value
            .map((story) => story.createdAt)
            .reduce((left, right) => left.isAfter(right) ? left : right);
        return latestB.compareTo(latestA);
      });

    return SizedBox(
      height: 102,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        children: [
          _StoryTile(
            label: latestOwnStory == null ? 'Your profile' : 'Your story',
            imageUrl: profile?.avatarUrl,
            initial: profile != null ? _initial(profile.displayName) : 'D',
            viewed: ownStories.isEmpty || ownStories.every((story) => story.isViewed),
            isOwnStory: true,
            showAddBadge: latestOwnStory == null,
            onTap: () async {
              if (latestOwnStory == null) {
                await showProfilePhotoPreview(
                  context,
                  imageUrl: profile?.avatarUrl,
                  displayName: profile?.displayName ?? 'Developer',
                );
              } else {
                await context.push(AppRoutes.storyViewerPath(latestOwnStory.id));
                if (context.mounted) {
                  ref.invalidate(storiesProvider);
                  ref.invalidate(homeLandingProvider);
                }
              }
            },
            onLongPress: () {
              showProfilePhotoPreview(
                context,
                imageUrl: profile?.avatarUrl,
                displayName: profile?.displayName ?? 'Developer',
              );
            },
            onAddTap: () {
              context.push('${AppRoutes.create}?mode=story');
            },
          ),
          for (final entry in orderedGroups) ...[
            const SizedBox(width: 14),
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
                    if (context.mounted) {
                      ref.invalidate(storiesProvider);
                      ref.invalidate(homeLandingProvider);
                    }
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
    this.showAddBadge = false,
    this.onLongPress,
    this.onAddTap,
  });

  final String label;
  final String? imageUrl;
  final String initial;
  final bool viewed;
  final bool isOwnStory;
  final bool showAddBadge;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onAddTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ringColors = viewed
        ? [colors.outlineVariant, colors.outlineVariant]
        : [colors.primary, colors.tertiary, colors.primary];

    return SizedBox(
      width: 68,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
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
                      if (showAddBadge)
                        Align(
                          alignment: Alignment.bottomRight,
                          child: Material(
                            color: colors.primary,
                            shape: const CircleBorder(),
                            child: InkWell(
                              onTap: onAddTap,
                              customBorder: const CircleBorder(),
                              child: Container(
                                width: 21,
                                height: 21,
                                decoration: BoxDecoration(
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
    this.feedStyle = false,
    super.key,
  });

  final SocialPost post;
  final bool isOwnPost;
  final bool compact;
  final bool feedStyle;

  @override
  ConsumerState<SocialPostCard> createState() => _SocialPostCardState();
}

class _SocialPostCardState extends ConsumerState<SocialPostCard> {
  late bool _liked = widget.post.isLiked;
  late bool _saved = widget.post.isSaved;
  late bool _following = widget.post.isFollowing;
  late bool _reposted = widget.post.isReposted;
  late bool _commentsEnabled = widget.post.commentsEnabled;
  late int _likes = widget.post.likesCount;
  late int _reposts = widget.post.repostsCount;
  String? _followState;
  bool _liking = false;
  bool _saving = false;
  bool _reposting = false;
  bool _followingBusy = false;
  bool _connecting = false;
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
        oldWidget.post.commentsEnabled != widget.post.commentsEnabled ||
        oldWidget.post.repostsCount != widget.post.repostsCount) {
      _liked = widget.post.isLiked;
      _saved = widget.post.isSaved;
      _following = widget.post.isFollowing;
      _reposted = widget.post.isReposted;
      _commentsEnabled = widget.post.commentsEnabled;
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
    final isCollab = post.postType == 'collaboration_request';
    final feedStyle = widget.feedStyle;
    final hasResources =
        (post.repositoryUrl != null && post.repositoryUrl!.trim().isNotEmpty) ||
        (post.projectUrl != null && post.projectUrl!.trim().isNotEmpty);

    return Container(
      margin: EdgeInsets.only(
        bottom: feedStyle
            ? 0
            : widget.compact
            ? 12
            : 16,
      ),
      decoration: feedStyle
          ? BoxDecoration(
              color: colors.surface,
              border: Border(
                bottom: BorderSide(
                  color: colors.outlineVariant.withValues(alpha: 0.62),
                ),
              ),
            )
          : BoxDecoration(
              color: colors.surface,
              border: Border.all(
                color: isCollab
                    ? colors.primary.withValues(alpha: 0.28)
                    : colors.outlineVariant.withValues(alpha: 0.48),
              ),
              borderRadius: BorderRadius.circular(widget.compact ? 16 : 18),
            ),
      clipBehavior: feedStyle ? Clip.none : Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: feedStyle
                ? const EdgeInsets.fromLTRB(16, 15, 8, 10)
                : widget.compact
                ? const EdgeInsets.fromLTRB(14, 12, 6, 8)
                : const EdgeInsets.fromLTRB(16, 14, 8, 10),
            child: Row(
              children: [
                InkWell(
                  onTap: () => context.push(
                    AppRoutes.publicProfilePath(post.authorId),
                  ),
                  customBorder: const CircleBorder(),
                  child: AuthorAvatar(
                    name: post.authorDisplayName,
                    imageUrl: post.authorAvatarUrl,
                    radius: feedStyle
                        ? 21
                        : widget.compact
                        ? 18
                        : 19,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: InkWell(
                              onTap: () => context.push(
                                AppRoutes.publicProfilePath(post.authorId),
                              ),
                              child: Text(
                                post.authorDisplayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.15,
                                ),
                              ),
                            ),
                          ),
                          if (!widget.isOwnPost) ...[
                            Text(
                              ' · ',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            _InlineFollowLink(
                              following: _following,
                              label:
                                  _followState ??
                                  (_following ? 'Following' : 'Follow'),
                              busy: _followingBusy,
                              onTap: _follow,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 1),
                      InkWell(
                        onTap: () => context.push(
                          AppRoutes.publicProfilePath(post.authorId),
                        ),
                        child: Text(
                          '@${post.authorUsername} · ${_relativeTime(post.createdAt)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _PostTypeChip(postType: post.postType),
                PopupMenuButton<String>(
                  tooltip: 'Post options',
                  onSelected: _handleMenu,
                  itemBuilder: (context) => [
                    if (widget.isOwnPost) ...[
                      const PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 18),
                            SizedBox(width: 10),
                            Text('Edit post'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'toggle_comments',
                        child: Row(
                          children: [
                            Icon(
                              _commentsEnabled
                                  ? Icons.mode_comment_outlined
                                  : Icons.comments_disabled_outlined,
                              size: 18,
                            ),
                            const SizedBox(width: 10),
                            Text(_commentsEnabled ? 'Turn comments off' : 'Turn comments on'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline_rounded, size: 18, color: Colors.red),
                            SizedBox(width: 10),
                            Text('Delete post', style: TextStyle(color: Colors.red)),
                          ],
                        ),
                      ),
                    ],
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
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
          if (post.title != null && post.title!.trim().isNotEmpty)
            Padding(
              padding: feedStyle
                  ? const EdgeInsets.fromLTRB(16, 0, 16, 12)
                  : widget.compact
                  ? const EdgeInsets.fromLTRB(14, 0, 14, 4)
                  : const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Text(
                post.title!,
                style: feedStyle
                    ? theme.textTheme.titleLarge?.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        height: 1.22,
                      )
                    : theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        height: 1.25,
                      ),
              ),
            ),
          if (post.caption.trim().isNotEmpty)
            Padding(
              padding: feedStyle
                  ? const EdgeInsets.fromLTRB(16, 0, 16, 13)
                  : widget.compact
                  ? const EdgeInsets.fromLTRB(14, 0, 14, 10)
                  : const EdgeInsets.fromLTRB(16, 0, 16, 12),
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
                      height: 1.46,
                      fontSize: feedStyle
                          ? 14.5
                          : widget.compact
                          ? 14
                          : 14.5,
                      color: colors.onSurface.withValues(alpha: 0.92),
                    ),
                  ),
                  if (widget.compact && post.caption.length > 150)
                    TextButton(
                      onPressed: () =>
                          setState(() => _captionExpanded = !_captionExpanded),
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
          if (post.media.isNotEmpty)
            Padding(
              padding: feedStyle
                  ? const EdgeInsets.fromLTRB(0, 0, 0, 12)
                  : EdgeInsets.fromLTRB(
                      widget.compact ? 14 : 16,
                      0,
                      widget.compact ? 14 : 16,
                      10,
                    ),
              child: _PostMediaGallery(
                media: post.media,
                edgeToEdge: feedStyle,
                onOpenVideo: () =>
                    context.push('${AppRoutes.reels}?postId=${post.id}'),
                onDoubleTapLike: _liked || _liking ? null : _toggleLike,
              ),
            ),
          if (hasResources ||
              post.techStack.isNotEmpty ||
              post.topics.isNotEmpty)
            Padding(
              padding: feedStyle
                  ? const EdgeInsets.fromLTRB(16, 0, 16, 12)
                  : widget.compact
                  ? const EdgeInsets.fromLTRB(14, 0, 14, 4)
                  : const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hasResources) ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (post.repositoryUrl != null &&
                            post.repositoryUrl!.trim().isNotEmpty)
                          _BuilderResourcePill(
                            label: 'Repo',
                            url: post.repositoryUrl!.trim(),
                            icon: Icons.code_rounded,
                            onCopy: () => _copyResourceUrl(
                              post.repositoryUrl!.trim(),
                              'Repository link copied.',
                            ),
                          ),
                        if (post.projectUrl != null &&
                            post.projectUrl!.trim().isNotEmpty)
                          _BuilderResourcePill(
                            label: 'Live demo',
                            url: post.projectUrl!.trim(),
                            icon: Icons.open_in_new_rounded,
                            onCopy: () => _copyResourceUrl(
                              post.projectUrl!.trim(),
                              'Project link copied.',
                            ),
                          ),
                      ],
                    ),
                    if (post.techStack.isNotEmpty || post.topics.isNotEmpty)
                      const SizedBox(height: 8),
                  ],
                  if (post.techStack.isNotEmpty || post.topics.isNotEmpty)
                    _StackAndTopicsWrap(
                      techStack: post.techStack,
                      topics: post.topics,
                      compact: widget.compact,
                    ),
                ],
              ),
            ),
          Padding(
            padding: feedStyle
                ? const EdgeInsets.fromLTRB(12, 3, 12, 9)
                : widget.compact
                ? const EdgeInsets.fromLTRB(10, 4, 10, 8)
                : const EdgeInsets.fromLTRB(12, 6, 12, 10),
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
                SizedBox(width: widget.compact ? 14 : 20),
                if (_commentsEnabled)
                  _EngagementButton(
                    icon: Icons.mode_comment_outlined,
                    label: post.commentsCount == 0
                        ? ''
                        : _formatCount(post.commentsCount),
                    tooltip: post.postType == 'technical_discussion'
                        ? 'Technical feedback'
                        : 'Comments',
                    onTap: _openComments,
                  ),
                if (_commentsEnabled)
                  SizedBox(width: widget.compact ? 14 : 20),
                _EngagementButton(
                  icon: Icons.repeat_rounded,
                  label: _reposts == 0 ? '' : _formatCount(_reposts),
                  tooltip: _reposted ? 'Undo repost' : 'Repost',
                  active: _reposted,
                  onTap: _reposting ? null : _toggleRepost,
                ),
                const Spacer(),
                if (isCollab && !widget.isOwnPost) ...[
                  _ConnectCollabButton(
                    busy: _connecting,
                    onTap: _connectWithBuilder,
                  ),
                  const SizedBox(width: 2),
                ],
                IconButton(
                  tooltip: _saved ? 'Unsave post' : 'Save post',
                  visualDensity: VisualDensity.compact,
                  onPressed: _saving ? null : _toggleSave,
                  icon: Icon(
                    _saved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    size: 21,
                    color: _saved ? colors.primary : colors.onSurfaceVariant,
                  ),
                ),
                IconButton(
                  tooltip: 'Copy post reference',
                  visualDensity: VisualDensity.compact,
                  onPressed: _copyReference,
                  icon: Icon(
                    Icons.send_outlined,
                    size: 20,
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
    if (!_commentsEnabled) return;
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
    if (value == 'edit' && widget.isOwnPost) {
      await _editOwnPost(repository);
      return;
    }
    if (value == 'toggle_comments' && widget.isOwnPost) {
      await _togglePostComments(repository);
      return;
    }
    if (value == 'delete' && widget.isOwnPost) {
      await _deleteOwnPost(repository);
      return;
    }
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

  Future<void> _editOwnPost(SocialRepository repository) async {
    final titleController = TextEditingController(text: widget.post.title ?? '');
    final captionController = TextEditingController(text: widget.post.caption);
    final repositoryController = TextEditingController(
      text: widget.post.repositoryUrl ?? '',
    );
    final projectController = TextEditingController(
      text: widget.post.projectUrl ?? '',
    );

    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit your post'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: captionController,
                minLines: 3,
                maxLines: 6,
                maxLength: 3000,
                decoration: const InputDecoration(
                  labelText: 'Caption',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: repositoryController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Repository link'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: projectController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Project link'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save changes'),
          ),
        ],
      ),
    );

    final title = titleController.text;
    final caption = captionController.text;
    final repositoryUrl = repositoryController.text;
    final projectUrl = projectController.text;
    titleController.dispose();
    captionController.dispose();
    repositoryController.dispose();
    projectController.dispose();
    if (save != true) return;

    try {
      await repository.updatePost(
        postId: widget.post.id,
        title: title,
        caption: caption,
        repositoryUrl: repositoryUrl,
        projectUrl: projectUrl,
      );
      _invalidateOwnPostData();
      if (!mounted) return;
      _showMessage('Post updated.');
      Navigator.of(context).maybePop();
    } catch (_) {
      _showMessage('Could not update this post. Check the caption and links.');
    }
  }

  Future<void> _togglePostComments(SocialRepository repository) async {
    final nextValue = !_commentsEnabled;
    try {
      await repository.setPostCommentsEnabled(
        widget.post.id,
        enabled: nextValue,
      );
      if (!mounted) return;
      setState(() => _commentsEnabled = nextValue);
      _invalidateOwnPostData();
      _showMessage(
        nextValue ? 'Comments are enabled.' : 'Comments are turned off.',
      );
    } catch (_) {
      _showMessage('Could not update the comment setting.');
    }
  }

  Future<void> _deleteOwnPost(SocialRepository repository) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this post?'),
        content: const Text(
          'This removes the post and its attached media. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep post'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final deleted = await repository.deletePost(widget.post.id);
      if (!deleted) {
        _showMessage('This post is no longer available.');
        return;
      }
      _invalidateOwnPostData();
      if (!mounted) return;
      _showMessage('Post deleted.');
      Navigator.of(context).maybePop();
    } catch (_) {
      _showMessage('Could not delete this post. Please try again.');
    }
  }

  void _invalidateOwnPostData() {
    ref.invalidate(profilePostsProvider(widget.post.authorId));
    ref.invalidate(currentDeveloperProfileStatsProvider);
    ref.invalidate(homeLandingProvider);
    ref.invalidate(recommendedFeedProvider);
    ref.invalidate(latestFeedProvider);
    ref.invalidate(homeFeedProvider(false));
    ref.invalidate(homeFeedProvider(true));
    ref.invalidate(reelsFeedProvider);
    ref.invalidate(popularReelsProvider);
  }

  Future<void> _copyReference() async {
    await Clipboard.setData(
      ClipboardData(
        text: 'HelloDev post: ${widget.post.id}\n${widget.post.caption}',
      ),
    );
    if (mounted) _showMessage('Post reference copied.');
  }

  Future<void> _copyResourceUrl(String url, String confirmation) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) _showMessage(confirmation);
  }

  Future<void> _connectWithBuilder() async {
    if (_connecting) return;
    final messaging = ref.read(messagingRepositoryProvider);
    if (messaging == null) {
      _showMessage('Sign in to connect with builders.');
      return;
    }

    setState(() => _connecting = true);
    try {
      final conversationId = await messaging.createConversation(
        participantIds: [widget.post.authorId],
      );
      if (!mounted) return;
      context.go(AppRoutes.conversationPath(conversationId));
    } catch (_) {
      if (mounted) {
        _showMessage('Could not start a conversation right now.');
      }
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _PostMediaGallery extends StatefulWidget {
  const _PostMediaGallery({
    required this.media,
    required this.onOpenVideo,
    this.onDoubleTapLike,
    this.edgeToEdge = false,
  });

  final List<SocialMediaItem> media;
  final VoidCallback onOpenVideo;
  final VoidCallback? onDoubleTapLike;
  final bool edgeToEdge;

  @override
  State<_PostMediaGallery> createState() => _PostMediaGalleryState();
}

class _PostMediaGalleryState extends State<_PostMediaGallery> {
  int _index = 0;
  bool _showHeartBurst = false;

  void _triggerDoubleTapLike() {
    widget.onDoubleTapLike?.call();
    setState(() => _showHeartBurst = true);
    Future<void>.delayed(const Duration(milliseconds: 550), () {
      if (mounted) setState(() => _showHeartBurst = false);
    });
  }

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
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.edgeToEdge ? 0 : 12),
            border: widget.edgeToEdge
                ? null
                : Border.all(
                    color: colors.outlineVariant.withValues(alpha: 0.45),
                  ),
          ),
          clipBehavior: Clip.antiAlias,
          child: AspectRatio(
            aspectRatio: aspectRatio,
            child: Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  itemCount: widget.media.length,
                  onPageChanged: (index) => setState(() => _index = index),
                  itemBuilder: (context, index) {
                    final media = widget.media[index];
                    if (media.mediaType == SocialMediaType.video) {
                      return _VideoPreview(
                        media: media,
                        onTap: widget.onOpenVideo,
                      );
                    }
                    return GestureDetector(
                      onTap: () =>
                          _showImage(context, media.url, media.altText),
                      onDoubleTap: _triggerDoubleTapLike,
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
                IgnorePointer(
                  child: Center(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 180),
                      opacity: _showHeartBurst ? 1 : 0,
                      child: AnimatedScale(
                        duration: const Duration(milliseconds: 200),
                        scale: _showHeartBurst ? 1.0 : 0.6,
                        curve: Curves.easeOutBack,
                        child: Icon(
                          Icons.favorite_rounded,
                          size: 68,
                          color: Colors.white.withValues(alpha: 0.92),
                          shadows: const [
                            Shadow(color: Colors.black38, blurRadius: 16),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.media.length > 1)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.58),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${activeIndex + 1}/${widget.media.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (label, icon, bg, fg) = switch (postType) {
      'build_log' => (
        'Build log',
        Icons.terminal_rounded,
        isDark ? const Color(0xFF1A2A52) : const Color(0xFFEDF2FF),
        isDark ? const Color(0xFF9AB4FF) : const Color(0xFF284CC4),
      ),
      'technical_discussion' => (
        'Discussion',
        Icons.forum_outlined,
        isDark ? const Color(0xFF3A2812) : const Color(0xFFFFF4E3),
        isDark ? const Color(0xFFF6C177) : const Color(0xFF986318),
      ),
      'collaboration_request' => (
        'Collab call',
        Icons.handshake_outlined,
        isDark ? const Color(0xFF2D1F4B) : const Color(0xFFF3ECFF),
        isDark ? const Color(0xFFCBB2FF) : const Color(0xFF693CB8),
      ),
      _ => (
        'Showcase',
        Icons.rocket_launch_outlined,
        isDark ? const Color(0xFF12332B) : const Color(0xFFE7F7F2),
        isDark ? const Color(0xFF6EE0C2) : const Color(0xFF117D60),
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w800,
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineFollowLink extends StatelessWidget {
  const _InlineFollowLink({
    required this.following,
    required this.label,
    required this.busy,
    required this.onTap,
  });

  final bool following;
  final String label;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: busy ? null : onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: following ? colors.onSurfaceVariant : colors.primary,
            fontWeight: FontWeight.w800,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

class _BuilderResourcePill extends StatelessWidget {
  const _BuilderResourcePill({
    required this.label,
    required this.url,
    required this.icon,
    required this.onCopy,
  });

  final String label;
  final String url;
  final IconData icon;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final hostLabel = _shortHost(url);

    return Material(
      color: colors.surfaceContainerHighest.withValues(alpha: 0.48),
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onCopy,
        borderRadius: BorderRadius.circular(9),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5.5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13.5, color: colors.primary),
              const SizedBox(width: 5),
              Text(
                '$label · $hostLabel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 5),
              Icon(
                Icons.copy_rounded,
                size: 12,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _shortHost(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.host.isEmpty) return raw;
    final host = uri.host.replaceFirst(RegExp(r'^www\.'), '');
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).take(2);
    if (segments.isEmpty) return host;
    return '$host/${segments.join('/')}';
  }
}

class _StackAndTopicsWrap extends StatelessWidget {
  const _StackAndTopicsWrap({
    required this.techStack,
    required this.topics,
    required this.compact,
  });

  final List<String> techStack;
  final List<String> topics;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final maxStack = compact ? 3 : 5;
    final maxTopics = compact ? 2 : 3;
    final visibleStack = techStack.take(maxStack).toList(growable: false);
    final visibleTopics = topics.take(maxTopics).toList(growable: false);
    final overflowCount =
        (techStack.length - visibleStack.length) +
        (topics.length - visibleTopics.length);

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final tech in visibleStack)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              tech,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurface.withValues(alpha: 0.88),
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
          ),
        for (final topic in visibleTopics)
          Text(
            '#$topic',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        if (overflowCount > 0)
          Text(
            '+$overflowCount',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}

class _ConnectCollabButton extends StatelessWidget {
  const _ConnectCollabButton({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Message builder to collaborate',
      child: FilledButton.tonalIcon(
        onPressed: busy ? null : onTap,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 30),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
          backgroundColor: colors.primaryContainer,
          foregroundColor: colors.onPrimaryContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        icon: busy
            ? const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.handshake_outlined, size: 14),
        label: const Text('Connect'),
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
    final url = imageUrl?.trim();

    if (url != null && url.isNotEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: colors.surfaceContainerHighest,
        child: ClipOval(
          child: SizedBox(
            width: radius * 2,
            height: radius * 2,
            child: Image.network(
              url,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return ColoredBox(
                  color: colors.surfaceContainerHighest,
                );
              },
              errorBuilder: (context, error, stackTrace) => ColoredBox(
                color: colors.primaryContainer,
                child: Center(
                  child: Text(
                    initial,
                    style: TextStyle(
                      color: colors.onPrimaryContainer,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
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
