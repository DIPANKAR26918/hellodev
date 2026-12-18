import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../../app/router/app_routes.dart';
import '../application/social_providers.dart';
import '../domain/social_models.dart';
import 'social_widgets.dart';

class ReelsScreen extends ConsumerStatefulWidget {
  const ReelsScreen({this.initialPostId, super.key});

  final String? initialPostId;

  @override
  ConsumerState<ReelsScreen> createState() => _ReelsScreenState();
}

class _ReelsScreenState extends ConsumerState<ReelsScreen> {
  PageController? _pageController;
  int _activeIndex = 0;

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reels = ref.watch(reelsFeedProvider);

    return ColoredBox(
      color: Colors.black,
      child: reels.when(
        loading: () =>
            const Center(child: CircularProgressIndicator(color: Colors.white)),
        error: (error, stackTrace) => _ReelsEmptyState(
          title: 'Reels could not load.',
          description: 'Check your connection and try again.',
          action: () => ref.invalidate(reelsFeedProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return _ReelsEmptyState(
              title: 'Your next build could be the first reel.',
              description: 'Share a short demo or build walkthrough.',
              action: () => context.go(AppRoutes.create),
              actionLabel: 'Create a reel',
            );
          }

          if (_pageController == null) {
            final initialIndex = items.indexWhere(
              (post) => post.id == widget.initialPostId,
            );
            _activeIndex = initialIndex < 0 ? 0 : initialIndex;
            _pageController = PageController(initialPage: _activeIndex);
          }

          return Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _pageController,
                scrollDirection: Axis.vertical,
                itemCount: items.length,
                onPageChanged: (index) => setState(() => _activeIndex = index),
                itemBuilder: (context, index) => _ReelPage(
                  post: items[index],
                  active: index == _activeIndex,
                ),
              ),
              Positioned(
                top: MediaQuery.paddingOf(context).top + 8,
                left: 12,
                child: IconButton(
                  onPressed: () => context.go(AppRoutes.feed),
                  tooltip: 'Back to Home',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.35),
                  ),
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                  ),
                ),
              ),
              Positioned(
                top: MediaQuery.paddingOf(context).top + 17,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Text(
                    'Reels',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ReelPage extends ConsumerStatefulWidget {
  const _ReelPage({required this.post, required this.active});

  final SocialPost post;
  final bool active;

  @override
  ConsumerState<_ReelPage> createState() => _ReelPageState();
}

class _ReelPageState extends ConsumerState<_ReelPage> {
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _tickerEnabled = true;
  bool _muted = true;
  bool _liked = false;
  bool _saved = false;
  bool _following = false;
  bool _reposted = false;
  int _likes = 0;
  int _reposts = 0;
  bool _busy = false;
  String? _activeCaption;
  bool _captionsEnabled = true;

  SocialMediaItem? get _video {
    for (final media in widget.post.media) {
      if (media.mediaType == SocialMediaType.video) return media;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _liked = widget.post.isLiked;
    _saved = widget.post.isSaved;
    _following = widget.post.isFollowing;
    _reposted = widget.post.isReposted;
    _likes = widget.post.likesCount;
    _reposts = widget.post.repostsCount;
    final media = _video;
    if (media != null) {
      _controller = VideoPlayerController.networkUrl(Uri.parse(media.url));
      _controller!.addListener(_updateActiveCaption);
      _initialize();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    if (tickerEnabled == _tickerEnabled) return;
    _tickerEnabled = tickerEnabled;

    if (!_tickerEnabled && _ready) {
      _controller?.pause();
    } else if (_tickerEnabled && _ready && widget.active) {
      _controller?.play();
    }
  }

  @override
  void didUpdateWidget(covariant _ReelPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id != widget.post.id) {
      _liked = widget.post.isLiked;
      _saved = widget.post.isSaved;
      _following = widget.post.isFollowing;
      _reposted = widget.post.isReposted;
      _likes = widget.post.likesCount;
      _reposts = widget.post.repostsCount;
    }
    if (oldWidget.active != widget.active && _ready) {
      if (widget.active && _tickerEnabled) {
        _controller?.play();
      } else {
        _controller?.pause();
      }
    }
  }

  void _updateActiveCaption() {
    final positionMs = _controller?.value.position.inMilliseconds ?? 0;
    String? nextCaption;
    for (final cue
        in _captionsEnabled
            ? (_video?.captionTracks ?? const <SocialCaptionCue>[])
            : const <SocialCaptionCue>[]) {
      if (positionMs >= cue.startMs && positionMs < cue.endMs) {
        nextCaption = cue.text;
        break;
      }
    }
    if (!mounted || nextCaption == _activeCaption) return;
    setState(() => _activeCaption = nextCaption);
  }

  Future<void> _initialize() async {
    try {
      await _controller!.initialize();
      await _controller!.setLooping(true);
      await _controller!.setVolume(_muted ? 0 : 1);
      if (!mounted) return;
      setState(() => _ready = true);
      if (widget.active && _tickerEnabled) await _controller!.play();
    } catch (_) {
      if (mounted) setState(() => _ready = false);
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_updateActiveCaption);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          onTap: _togglePlayback,
          child: ColoredBox(
            color: const Color(0xFF080A10),
            child: _ready && _controller != null
                ? Semantics(
                    label: _video?.transcript?.isNotEmpty == true
                        ? _video!.transcript
                        : 'Video content. ${_video?.altText ?? post.caption}',
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: _controller!.value.size.width,
                        height: _controller!.value.size.height,
                        child: VideoPlayer(_controller!),
                      ),
                    ),
                  )
                : _video?.thumbnailUrl != null
                ? Image.network(
                    _video!.thumbnailUrl!,
                    fit: BoxFit.cover,
                    semanticLabel: _video!.altText,
                  )
                : const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x42000000),
                Colors.transparent,
                Color(0xB8000000),
              ],
              stops: [0, 0.38, 1],
            ),
          ),
        ),
        Positioned(
          right: 10,
          bottom: 105,
          child: Column(
            children: [
              _ReelAction(
                icon: _liked
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                label: _formatCount(_likes),
                active: _liked,
                activeColor: const Color(0xFFFF5E83),
                onTap: _toggleLike,
              ),
              const SizedBox(height: 20),
              _ReelAction(
                icon: Icons.mode_comment_outlined,
                label: _formatCount(post.commentsCount),
                onTap: _openComments,
              ),
              const SizedBox(height: 20),
              _ReelAction(
                icon: Icons.repeat_rounded,
                label: _formatCount(_reposts),
                active: _reposted,
                onTap: _toggleRepost,
              ),
              const SizedBox(height: 20),
              _ReelAction(
                icon: _saved
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                label: 'Save',
                active: _saved,
                onTap: _toggleSave,
              ),
              const SizedBox(height: 20),
              _ReelAction(
                icon: Icons.volume_up_rounded,
                label: _muted ? 'Muted' : 'Sound',
                onTap: _toggleMute,
              ),
              if (_video?.captionTracks.isNotEmpty == true) ...[
                const SizedBox(height: 20),
                _ReelAction(
                  icon: _captionsEnabled
                      ? Icons.closed_caption_rounded
                      : Icons.closed_caption_off_rounded,
                  label: 'CC',
                  active: _captionsEnabled,
                  onTap: () {
                    setState(() => _captionsEnabled = !_captionsEnabled);
                    if (!_captionsEnabled) {
                      setState(() => _activeCaption = null);
                    }
                  },
                ),
              ],
            ],
          ),
        ),
        if (_activeCaption != null)
          Positioned(
            left: 22,
            right: 92,
            bottom: 165,
            child: IgnorePointer(
              child: Center(
                child: Semantics(
                  liveRegion: true,
                  label: _activeCaption,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.68),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _activeCaption!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        height: 1.3,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          left: 16,
          right: 86,
          bottom: 28,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () => context.push(
                      AppRoutes.publicProfilePath(post.authorId),
                    ),
                    child: AuthorAvatar(
                      name: post.authorDisplayName,
                      imageUrl: post.authorAvatarUrl,
                      radius: 18,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: InkWell(
                      onTap: () => context.push(
                        AppRoutes.publicProfilePath(post.authorId),
                      ),
                      child: Text(
                        '@${post.authorUsername}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  if (post.authorId !=
                      ref.read(socialRepositoryProvider)?.currentUserId)
                    OutlinedButton(
                      onPressed: _follow,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                      ),
                      child: Text(_following ? 'Following' : 'Follow'),
                    ),
                ],
              ),
              if (post.caption.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  post.caption,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    height: 1.35,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              const Row(
                children: [
                  Icon(
                    Icons.music_note_rounded,
                    color: Colors.white70,
                    size: 15,
                  ),
                  SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      'Original audio · HelloDev',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_controller != null && _ready && !_controller!.value.isPlaying)
          Center(
            child: Icon(
              Icons.play_arrow_rounded,
              color: Colors.white.withValues(alpha: 0.88),
              size: 70,
            ),
          ),
        if (_busy)
          const Center(child: CircularProgressIndicator(color: Colors.white)),
      ],
    );
  }

  Future<void> _togglePlayback() async {
    if (!_ready || _controller == null) return;
    if (_controller!.value.isPlaying) {
      await _controller!.pause();
    } else if (widget.active) {
      await _controller!.play();
    }
    if (mounted) setState(() {});
  }

  Future<void> _toggleMute() async {
    _muted = !_muted;
    await _controller?.setVolume(_muted ? 0 : 1);
    if (mounted) setState(() {});
  }

  Future<void> _toggleLike() async {
    if (_busy) return;
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) return;
    final wasLiked = _liked;
    setState(() {
      _busy = true;
      _liked = !wasLiked;
      _likes = (_likes + (wasLiked ? -1 : 1)).clamp(0, 1 << 30).toInt();
    });
    try {
      await repository.toggleLike(widget.post.id, currentlyLiked: wasLiked);
    } catch (_) {
      if (mounted) {
        setState(() {
          _liked = wasLiked;
          _likes = widget.post.likesCount;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleSave() async {
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) return;
    final previous = _saved;
    setState(() => _saved = !previous);
    try {
      await repository.toggleSave(widget.post.id, currentlySaved: previous);
    } catch (_) {
      if (mounted) setState(() => _saved = previous);
    }
  }

  Future<void> _toggleRepost() async {
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) return;
    final previous = _reposted;
    setState(() {
      _reposted = !previous;
      _reposts = (_reposts + (previous ? -1 : 1)).clamp(0, 1 << 30).toInt();
    });
    try {
      await repository.toggleRepost(
        widget.post.id,
        currentlyReposted: previous,
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _reposted = previous;
          _reposts = widget.post.repostsCount;
        });
      }
    }
  }

  Future<void> _follow() async {
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) return;
    final previous = _following;
    setState(() => _following = !previous);
    try {
      final state = await repository.toggleFollow(widget.post.authorId);
      if (mounted) setState(() => _following = state == 'accepted');
    } catch (_) {
      if (mounted) setState(() => _following = previous);
    }
  }

  Future<void> _openComments() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CommentsSheet(postId: widget.post.id),
    );
    ref.invalidate(reelsFeedProvider);
    ref.invalidate(popularReelsProvider);
  }
}

class _ReelAction extends StatelessWidget {
  const _ReelAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.activeColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 54,
        child: Column(
          children: [
            Icon(
              icon,
              size: 29,
              color: active ? (activeColor ?? Colors.white) : Colors.white,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReelsEmptyState extends StatelessWidget {
  const _ReelsEmptyState({
    required this.title,
    required this.description,
    required this.action,
    this.actionLabel = 'Refresh',
  });

  final String title;
  final String description;
  final VoidCallback action;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.movie_creation_outlined,
              color: Colors.white70,
              size: 45,
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 20,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, height: 1.5),
            ),
            const SizedBox(height: 17),
            FilledButton(onPressed: action, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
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
