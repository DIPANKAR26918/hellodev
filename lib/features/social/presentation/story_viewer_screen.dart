import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../application/social_providers.dart';
import '../domain/social_models.dart';
import 'social_widgets.dart';

class StoryViewerScreen extends ConsumerStatefulWidget {
  const StoryViewerScreen({required this.storyId, super.key});

  final String storyId;

  @override
  ConsumerState<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends ConsumerState<StoryViewerScreen> {
  int _index = 0;
  bool _resolvedInitialIndex = false;
  double _progress = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final storiesAsync = ref.watch(storiesProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      body: storiesAsync.when(
        loading: () =>
            const Center(child: CircularProgressIndicator(color: Colors.white)),
        error: (error, stackTrace) => const Center(
          child: Text(
            'Stories are unavailable.',
            style: TextStyle(color: Colors.white),
          ),
        ),
        data: (stories) {
          if (stories.isEmpty) {
            return const Center(
              child: Text(
                'This story has expired.',
                style: TextStyle(color: Colors.white),
              ),
            );
          }
          if (!_resolvedInitialIndex) {
            final match = stories.indexWhere(
              (story) => story.id == widget.storyId,
            );
            _index = match < 0 ? 0 : match;
            _resolvedInitialIndex = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _startStoryTimer();
              _markViewed(stories[_index]);
            });
          }
          if (_index >= stories.length) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) context.pop();
            });
            return const SizedBox.shrink();
          }

          final story = stories[_index];
          return GestureDetector(
            onTapUp: (details) {
              final width = MediaQuery.sizeOf(context).width;
              if (details.localPosition.dx < width * 0.34) {
                _previous(stories);
              } else {
                _next(stories);
              }
            },
            onLongPressStart: (_) => _timer?.cancel(),
            onLongPressEnd: (_) => _startStoryTimer(),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _StoryMedia(story: story),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x86000000),
                        Colors.transparent,
                        Color(0x55000000),
                      ],
                      stops: [0, 0.26, 1],
                    ),
                  ),
                ),
                Positioned(
                  top: MediaQuery.paddingOf(context).top + 8,
                  left: 12,
                  right: 12,
                  child: Row(
                    children: [
                      for (var i = 0; i < stories.length; i++)
                        Expanded(
                          child: Container(
                            height: 3,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.24),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: i < _index
                                  ? 1
                                  : i == _index
                                  ? _progress
                                  : 0,
                              child: const DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.all(
                                    Radius.circular(8),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Positioned(
                  top: MediaQuery.paddingOf(context).top + 22,
                  left: 15,
                  right: 12,
                  child: Row(
                    children: [
                      AuthorAvatar(
                        name: story.authorDisplayName,
                        imageUrl: story.authorAvatarUrl,
                        radius: 17,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          story.authorUsername == 'developer'
                              ? story.authorDisplayName
                              : '@${story.authorUsername}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      Text(
                        _timeAgo(story.createdAt),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                        ),
                      ),
                      IconButton(
                        onPressed: () => context.pop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                if (story.caption.isNotEmpty)
                  Positioned(
                    left: 18,
                    right: 18,
                    bottom: 35 + MediaQuery.paddingOf(context).bottom,
                    child: Text(
                      story.caption,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _startStoryTimer() {
    _timer?.cancel();
    _progress = 0;
    _timer = Timer.periodic(const Duration(milliseconds: 50), (timer) {
      if (!mounted) return;
      setState(() => _progress += 0.01);
      if (_progress >= 1) {
        timer.cancel();
        final stories =
            ref.read(storiesProvider).asData?.value ?? const <SocialStory>[];
        _next(stories);
      }
    });
  }

  void _previous(List<SocialStory> stories) {
    _timer?.cancel();
    if (_index == 0) {
      context.pop();
      return;
    }
    setState(() {
      _index--;
      _progress = 0;
    });
    _markViewed(stories[_index]);
    _startStoryTimer();
  }

  void _next(List<SocialStory> stories) {
    _timer?.cancel();
    if (_index >= stories.length - 1) {
      context.pop();
      return;
    }
    setState(() {
      _index++;
      _progress = 0;
    });
    _markViewed(stories[_index]);
    _startStoryTimer();
  }

  Future<void> _markViewed(SocialStory story) async {
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) return;
    try {
      await repository.markStoryViewed(story.id);
    } catch (_) {
      // Viewing should not interrupt playback if a view event fails.
    }
  }
}

class _StoryMedia extends StatefulWidget {
  const _StoryMedia({required this.story});

  final SocialStory story;

  @override
  State<_StoryMedia> createState() => _StoryMediaState();
}

class _StoryMediaState extends State<_StoryMedia> {
  VideoPlayerController? _controller;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void didUpdateWidget(covariant _StoryMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.story.id != widget.story.id) {
      _controller?.dispose();
      _controller = null;
      _ready = false;
      _initialize();
    }
  }

  Future<void> _initialize() async {
    if (widget.story.mediaType != SocialMediaType.video) return;
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.story.mediaUrl),
    );
    _controller = controller;
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.play();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _ready = false);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.story.mediaType == SocialMediaType.image) {
      return Image.network(widget.story.mediaUrl, fit: BoxFit.contain);
    }
    if (!_ready || _controller == null) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: AspectRatio(
          aspectRatio: _controller!.value.aspectRatio,
          child: VideoPlayer(_controller!),
        ),
      ),
    );
  }
}

String _timeAgo(DateTime date) {
  final minutes = DateTime.now().difference(date).inMinutes;
  if (minutes < 1) return 'now';
  if (minutes < 60) return '${minutes}m';
  final hours = minutes ~/ 60;
  if (hours < 24) return '${hours}h';
  return '${minutes ~/ 1440}d';
}
