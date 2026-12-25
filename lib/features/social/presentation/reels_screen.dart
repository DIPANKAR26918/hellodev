import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/layout/app_adaptive_modal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:interactive_media_ads/interactive_media_ads.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../app/router/app_routes.dart';
import '../application/social_providers.dart';
import '../data/reel_video_cache.dart';
import '../domain/social_models.dart';
import 'social_widgets.dart';

class ReelsScreen extends ConsumerStatefulWidget {
  const ReelsScreen({this.initialPostId, this.initialPost, super.key});

  final String? initialPostId;
  final SocialPost? initialPost;

  @override
  ConsumerState<ReelsScreen> createState() => _ReelsScreenState();
}

class _ReelsScreenState extends ConsumerState<ReelsScreen> {
  static const _reelsPageSize = 20;

  PageController? _pageController;
  int _activeIndex = 0;
  final List<SocialPost> _additionalReels = <SocialPost>[];
  int _nextReelOffset = _reelsPageSize;
  bool _isLoadingMore = false;
  bool _hasMoreReels = true;
  bool _loadMoreFailed = false;
  final Set<String> _prefetchedReelCacheIds = <String>{};

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  List<_ReelFeedEntry> _buildFeedEntries(List<SocialPost> posts) {
    final adUnitId = _nativeReelAdUnitId;
    if (adUnitId.isEmpty || !_supportsNativeReelAds) {
      return posts.map(_ReelFeedEntry.content).toList(growable: false);
    }

    final entries = <_ReelFeedEntry>[];
    var organicSinceAd = 0;
    var nextAdAfter = 12;
    for (final post in posts) {
      entries.add(_ReelFeedEntry.content(post));
      organicSinceAd++;
      if (organicSinceAd >= nextAdAfter) {
        entries.add(_ReelFeedEntry.ad(entries.where((entry) => entry.isAd).length));
        organicSinceAd = 0;
        // Vary spacing modestly so ad breaks do not feel mechanical.
        nextAdAfter = 12 + (post.id.hashCode.abs() % 4);
      }
    }
    return entries;
  }

  bool get _supportsNativeReelAds =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  String get _nativeReelAdUnitId {
    const configured = String.fromEnvironment(
      'HELLODEV_REEL_NATIVE_AD_UNIT_ID',
    );
    if (configured.isNotEmpty) return configured;
    if (kDebugMode && _supportsNativeReelAds) {
      return defaultTargetPlatform == TargetPlatform.iOS
          ? 'ca-app-pub-3940256099942544/3986624511'
          : 'ca-app-pub-3940256099942544/2247696110';
    }
    return '';
  }

  Future<void> _loadMoreReels() async {
    if (_isLoadingMore || !_hasMoreReels) return;
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) return;

    setState(() {
      _isLoadingMore = true;
      _loadMoreFailed = false;
    });

    try {
      final nextPage = await repository.fetchReels(
        limit: _reelsPageSize,
        offset: _nextReelOffset,
      );
      if (!mounted) return;
      setState(() {
        _nextReelOffset += _reelsPageSize;
        _additionalReels.addAll(nextPage);
        _hasMoreReels = nextPage.isNotEmpty;
      });
    } catch (_) {
      if (mounted) setState(() => _loadMoreFailed = true);
    } finally {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _handlePageChanged(int index, List<_ReelFeedEntry> items) {
    setState(() => _activeIndex = index);
    final nextContent = items.skip(index + 1).firstWhere(
      (entry) => !entry.isAd,
      orElse: () => const _ReelFeedEntry.ad(-1),
    );
    if (nextContent.post != null) {
      unawaited(_prefetchNextReel(nextContent.post!));
    }
    if (index >= items.length - 4) {
      unawaited(_loadMoreReels());
    }
  }

  Future<void> _prefetchNextReel(SocialPost post) async {
    final repository = ref.read(socialRepositoryProvider);
    final viewerId = repository?.currentUserId;
    if (viewerId == null) return;

    SocialMediaItem? video;
    for (final media in post.media) {
      if (media.mediaType == SocialMediaType.video) {
        video = media;
        break;
      }
    }
    if (video == null) return;

    final cacheId = ReelVideoCache.cacheId(
      viewerId: viewerId,
      mediaId: video.id,
    );
    if (cacheId == null || !_prefetchedReelCacheIds.add(cacheId)) return;

    await ReelVideoCache.prefetch(
      url: video.url,
      cacheId: cacheId,
      cacheSegments: 2,
    );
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
        data: (firstPage) {
          final selectedPost = widget.initialPost;
          final items = <SocialPost>[
            if (selectedPost != null &&
                (selectedPost.format == SocialPostFormat.reel ||
                    selectedPost.format == SocialPostFormat.video))
              selectedPost,
            ...firstPage.where((post) => post.id != selectedPost?.id),
            ..._additionalReels.where((post) => post.id != selectedPost?.id),
          ];
          if (items.isEmpty) {
            return _ReelsEmptyState(
              title: 'Your next build could be the first reel.',
              description: 'Share a short demo or a longer technical walkthrough.',
              action: () => context.go(AppRoutes.create),
              actionLabel: 'Create a video',
            );
          }
          final entries = _buildFeedEntries(items);

          if (_pageController == null) {
            final targetPostId = widget.initialPostId ?? selectedPost?.id;
            final initialIndex = targetPostId == null
                ? -1
                : entries.indexWhere((entry) => entry.post?.id == targetPostId);
            _activeIndex = initialIndex < 0 ? 0 : initialIndex;
            _pageController = PageController(initialPage: _activeIndex);
            final nextContent = entries.skip(_activeIndex + 1).firstWhere(
              (entry) => !entry.isAd,
              orElse: () => const _ReelFeedEntry.ad(-1),
            );
            if (nextContent.post != null) {
              unawaited(_prefetchNextReel(nextContent.post!));
            }
          }

          return Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _pageController,
                allowImplicitScrolling: true,
                scrollDirection: Axis.vertical,
                itemCount: entries.length,
                onPageChanged: (index) => _handlePageChanged(index, entries),
                itemBuilder: (context, index) {
                  final entry = entries[index];
                  if (entry.isAd) {
                    return _ReelFeedAdPage(
                      key: ValueKey('reel-native-ad-${entry.adSlot}'),
                      adUnitId: _nativeReelAdUnitId,
                    );
                  }
                  final post = entry.post!;
                  final reel = _ReelPage(
                    key: ValueKey(post.id),
                    post: post,
                    active: index == _activeIndex,
                    preload: index == _activeIndex + 1,
                  );
                  if (!kIsWeb || MediaQuery.sizeOf(context).width < 1160) {
                    return reel;
                  }
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 540),
                      child: AspectRatio(
                        aspectRatio: 9 / 16,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: reel,
                        ),
                      ),
                    ),
                  );
                },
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
              if (_isLoadingMore)
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 18,
                  child: Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              if (_loadMoreFailed)
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 12,
                  child: Center(
                    child: FilledButton.tonalIcon(
                      onPressed: _loadMoreReels,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Retry loading more'),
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

class _ReelFeedEntry {
  const _ReelFeedEntry.content(this.post)
      : adSlot = null;

  const _ReelFeedEntry.ad(this.adSlot)
      : post = null;

  final SocialPost? post;
  final int? adSlot;

  bool get isAd => post == null;
}

class _ReelFeedAdPage extends StatefulWidget {
  const _ReelFeedAdPage({
    required this.adUnitId,
    super.key,
  });

  final String adUnitId;

  @override
  State<_ReelFeedAdPage> createState() => _ReelFeedAdPageState();
}

class _ReelFeedAdPageState extends State<_ReelFeedAdPage> {
  NativeAd? _ad;
  bool _loaded = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _loadAd();
  }

  void _loadAd() {
    final ad = NativeAd(
      adUnitId: widget.adUnitId,
      request: const AdRequest(),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: TemplateType.medium,
        cornerRadius: 16,
      ),
      listener: NativeAdListener(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }
          setState(() {
            _ad = ad as NativeAd;
            _loaded = true;
          });
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          if (mounted) setState(() => _failed = true);
        },
      ),
    );
    _ad = ad;
    ad.load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF080A10),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 64, 18, 28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.campaign_outlined, color: Colors.white70, size: 16),
                  SizedBox(width: 6),
                  Text(
                    'Sponsored',
                    style: TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .4,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (_loaded && _ad != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 320,
                    minHeight: 320,
                    maxWidth: 400,
                    maxHeight: 400,
                  ),
                  child: AdWidget(ad: _ad!),
                )
              else if (!_failed)
                const SizedBox(
                  height: 320,
                  child: Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  ),
                )
              else
                const SizedBox(
                  height: 320,
                  child: Center(
                    child: Text(
                      'This sponsored placement is unavailable right now.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                ),
              const SizedBox(height: 18),
              const Text(
                'Your next developer video is one swipe away.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReelPage extends ConsumerStatefulWidget {
  const _ReelPage({
    required this.post,
    required this.active,
    this.preload = false,
    super.key,
  });

  final SocialPost post;
  final bool active;
  final bool preload;

  @override
  ConsumerState<_ReelPage> createState() => _ReelPageState();
}

class _ReelPageState extends ConsumerState<_ReelPage>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _initializing = false;
  bool _tickerEnabled = false;
  bool _lifecycleResumed = true;
  bool _userPaused = false;
  bool _warmingActiveReel = false;
  bool _timelineVisible = true;
  bool _playbackFeedbackVisible = false;
  bool _playbackFeedbackWasPaused = false;
  Timer? _timelineTimer;
  Timer? _playbackFeedbackTimer;
  Timer? _contentProgressTimer;
  int _controllerGeneration = 0;
  bool _adOverlayVisible = false;
  bool _imaRequestStarted = false;
  bool _imaContentCompleteSent = false;
  AdsLoader? _adsLoader;
  AdsManager? _adsManager;
  static const _longVideoMidrollTag = String.fromEnvironment(
    'HELLODEV_LONG_VIDEO_MIDROLL_VMAP_URL',
  );
  final ContentProgressProvider _contentProgressProvider =
      ContentProgressProvider();
  String? _playbackError;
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

  bool get _shouldPrepare => widget.active || widget.preload;

  bool get _supportsMidrollAds =>
      !kIsWeb &&
      widget.post.isLongVideo &&
      _longVideoMidrollTag.trim().isNotEmpty &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  late final AdDisplayContainer _adDisplayContainer = AdDisplayContainer(
    onContainerAdded: _onAdContainerAdded,
  );

  void _onAdContainerAdded(AdDisplayContainer container) {
    if (!_supportsMidrollAds || _adsLoader != null || !mounted) return;
    final loader = AdsLoader(
      container: container,
      onAdsLoaded: (data) {
        if (!mounted) {
          data.manager.destroy();
          return;
        }
        final manager = data.manager;
        _adsManager = manager;
        manager.setAdsManagerDelegate(
          AdsManagerDelegate(
            onAdEvent: (event) {
              switch (event.type) {
                case AdEventType.loaded:
                  manager.start();
                case AdEventType.contentPauseRequested:
                  _pauseContentForAd();
                case AdEventType.contentResumeRequested:
                  unawaited(_resumeContentAfterAd());
                case AdEventType.allAdsCompleted:
                  _contentProgressTimer?.cancel();
                  manager.destroy();
                  if (identical(_adsManager, manager)) _adsManager = null;
                case AdEventType.clicked:
                case AdEventType.complete:
                case _:
                  break;
              }
            },
            onAdErrorEvent: (event) {
              debugPrint('HelloDev mid-roll ad failed: ${event.error.message}');
              unawaited(_resumeContentAfterAd());
            },
          ),
        );
        manager.init(
          settings: AdsRenderingSettings(enablePreloading: true),
        );
      },
      onAdsLoadError: (data) {
        debugPrint('HelloDev mid-roll request failed: ${data.error.message}');
        unawaited(_resumeContentAfterAd());
      },
    );
    _adsLoader = loader;
    unawaited(
      loader.requestAds(
        AdsRequest(
          adTagUrl: _longVideoMidrollTag,
          contentProgressProvider: _contentProgressProvider,
        ),
      ),
    );
  }

  void _pauseContentForAd() {
    _contentProgressTimer?.cancel();
    _contentProgressTimer = null;
    _controller?.pause();
    if (mounted) setState(() => _adOverlayVisible = true);
  }

  Future<void> _resumeContentAfterAd() async {
    if (!mounted) return;
    setState(() => _adOverlayVisible = false);
    final controller = _controller;
    if (controller == null || !_ready || !widget.active || _userPaused) return;
    await controller.play();
    _startContentProgressUpdates();
  }

  void _startContentProgressUpdates() {
    if (!_supportsMidrollAds ||
        _adsManager == null ||
        !widget.active ||
        _adOverlayVisible) {
      return;
    }
    _contentProgressTimer?.cancel();
    _contentProgressTimer = Timer.periodic(
      const Duration(milliseconds: 200),
      (timer) async {
        final controller = _controller;
        if (!mounted ||
            controller == null ||
            !controller.value.isInitialized ||
            !controller.value.isPlaying ||
            _adOverlayVisible) {
          return;
        }
        await _contentProgressProvider.setProgress(
          progress: controller.value.position,
          duration: controller.value.duration,
        );
      },
    );
  }

  void _requestMidrollsWhenVideoIsReady() {
    if (!_supportsMidrollAds || _imaRequestStarted || !mounted) return;
    _imaRequestStarted = true;
    // The IMA SDK does not accept requests until its display container is
    // attached to the native view hierarchy. The overlay remains mounted.
    setState(() {});
  }

  SocialMediaItem? get _video {
    for (final media in widget.post.media) {
      if (media.mediaType == SocialMediaType.video) return media;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lifecycleResumed = WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (widget.active && _lifecycleResumed) {
      unawaited(WakelockPlus.enable());
    }
    _liked = widget.post.isLiked;
    _saved = widget.post.isSaved;
    _following = widget.post.isFollowing;
    _reposted = widget.post.isReposted;
    _likes = widget.post.likesCount;
    _reposts = widget.post.repostsCount;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    if (tickerEnabled == _tickerEnabled) return;
    _tickerEnabled = tickerEnabled;
    if (_tickerEnabled && _shouldPrepare) {
      if (_controller == null && !_initializing) _initialize();
    } else if (!_tickerEnabled) {
      _releaseController();
    }
    _syncPlayback();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycleResumed = state == AppLifecycleState.resumed;
    if (_lifecycleResumed && widget.active) {
      unawaited(WakelockPlus.enable());
    } else {
      unawaited(WakelockPlus.disable());
    }
    if (_lifecycleResumed) {
      unawaited(_ensureProxyAndSyncPlayback());
    } else {
      _syncPlayback();
    }
  }

  Future<void> _ensureProxyAndSyncPlayback() async {
    await ReelVideoCache.ensureProxyRunning();
    if (mounted) {
      _syncPlayback();
      if (widget.active && !_userPaused) _showTimelineBriefly();
    }
  }

  @override
  void didUpdateWidget(covariant _ReelPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      if (widget.active && _lifecycleResumed) {
        unawaited(WakelockPlus.enable());
      } else {
        unawaited(WakelockPlus.disable());
      }
    }
    final postChanged = oldWidget.post.id != widget.post.id;
    if (postChanged) {
      _liked = widget.post.isLiked;
      _saved = widget.post.isSaved;
      _following = widget.post.isFollowing;
      _reposted = widget.post.isReposted;
      _likes = widget.post.likesCount;
      _reposts = widget.post.repostsCount;
      _userPaused = false;
      _playbackFeedbackTimer?.cancel();
      _playbackFeedbackVisible = false;
      _releaseController();
    }

    if (!oldWidget.active && widget.active) {
      _userPaused = false;
      _timelineVisible = true;
      _scheduleTimelineHide();
      if (_controller != null) unawaited(_warmActiveReel());
    }
    if (_shouldPrepare) {
      if (_tickerEnabled && _controller == null && !_initializing) {
        _initialize();
      }
    } else {
      _contentProgressTimer?.cancel();
      _contentProgressTimer = null;
      _releaseController();
    }
    _syncPlayback();
  }

  Future<void> _warmActiveReel() async {
    final media = _video;
    final viewerId = ref.read(socialRepositoryProvider)?.currentUserId;
    final cacheId = media == null
        ? null
        : ReelVideoCache.cacheId(viewerId: viewerId, mediaId: media.id);
    if (media == null || cacheId == null) return;

    _warmingActiveReel = true;
    _timelineTimer?.cancel();
    if (mounted) setState(() {});
    try {
      await ReelVideoCache.prepareForPlayback(
        url: media.url,
        cacheId: cacheId,
        loadWholeSmallReel: true,
      );
    } catch (error) {
      debugPrint('Reel RAM warm-up failed for ${media.id}: $error');
    } finally {
      if (mounted) {
        _warmingActiveReel = false;
        _timelineVisible = true;
        _syncPlayback();
        setState(() {});
        _scheduleTimelineHide();
      }
    }
  }

  void _showTimelineBriefly() {
    _timelineTimer?.cancel();
    if (mounted) setState(() => _timelineVisible = true);
    _scheduleTimelineHide();
  }

  void _scheduleTimelineHide() {
    _timelineTimer?.cancel();
    _timelineTimer = Timer(const Duration(milliseconds: 1600), () {
      if (!mounted ||
          _userPaused ||
          _controller?.value.isPlaying != true) {
        return;
      }
      setState(() => _timelineVisible = false);
    });
  }

  void _seekToFraction(double fraction) {
    final controller = _controller;
    if (controller == null || !_ready) return;
    final progress = fraction.clamp(0.0, 1.0).toDouble();
    final milliseconds =
        (controller.value.duration.inMilliseconds * progress).round();
    unawaited(
      controller
          .seekTo(Duration(milliseconds: milliseconds))
          .catchError((Object _) {}),
    );
  }

  void _updateActiveCaption() {
    final playerValue = _controller?.value;
    if (playerValue == null) return;
    final positionMs = playerValue.position.inMilliseconds;
    if (playerValue.isCompleted &&
        _supportsMidrollAds &&
        !_imaContentCompleteSent) {
      _imaContentCompleteSent = true;
      _adsLoader?.contentComplete();
    }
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
    final nextPlaybackError = playerValue.hasError
        ? 'Connection interrupted. Reconnect and retry.'
        : _playbackError;
    if (!mounted ||
        (nextCaption == _activeCaption &&
            nextPlaybackError == _playbackError)) {
      return;
    }
    setState(() {
      _activeCaption = nextCaption;
      _playbackError = nextPlaybackError;
    });
  }

  bool _isCurrentController(
    VideoPlayerController controller,
    int generation,
  ) =>
      mounted &&
      generation == _controllerGeneration &&
      identical(_controller, controller);

  Future<void> _initialize() async {
    final media = _video;
    if (!_shouldPrepare ||
        !_tickerEnabled ||
        media == null ||
        _initializing ||
        _controller != null) {
      return;
    }

    _initializing = true;
    _playbackError = null;
    if (mounted) setState(() {});

    final viewerId = ref.read(socialRepositoryProvider)?.currentUserId;
    final cacheId = ReelVideoCache.cacheId(
      viewerId: viewerId,
      mediaId: media.id,
    );
    final originalUri = Uri.parse(media.url);
    Uri? ramUri;
    if (cacheId != null) {
      ramUri = await ReelVideoCache.prepareForPlayback(
        url: media.url,
        cacheId: cacheId,
        // A preloaded neighbour gets its opening ranges. Once active, a small
        // Reel is warmed completely before playback is allowed to begin.
        loadWholeSmallReel: widget.active,
      );
    }
    if (!mounted || !_shouldPrepare) return;

    final playbackTargets = <Uri>[
      if (ramUri != null && ramUri != originalUri) ramUri,
      originalUri,
    ];

    for (var attempt = 0; attempt < playbackTargets.length; attempt++) {
      final generation = ++_controllerGeneration;
      final controller = VideoPlayerController.networkUrl(
        playbackTargets[attempt],
      );
      _controller = controller;
      controller.addListener(_updateActiveCaption);

      try {
        await controller.initialize();
        if (!_isCurrentController(controller, generation)) {
          await controller.dispose();
          return;
        }
        await controller.setLooping(!widget.post.isLongVideo);
        await controller.setVolume(_muted ? 0 : 1);
        if (!_isCurrentController(controller, generation)) {
          await controller.dispose();
          return;
        }
        setState(() {
          _ready = true;
          _initializing = false;
          _playbackError = null;
          _timelineVisible = true;
        });
        _syncPlayback();
        _showTimelineBriefly();
        _requestMidrollsWhenVideoIsReady();
        _startContentProgressUpdates();
        return;
      } catch (error) {
        final isCurrent = _isCurrentController(controller, generation);
        controller.removeListener(_updateActiveCaption);
        if (isCurrent) _controller = null;
        try {
          await controller.dispose();
        } catch (_) {
          // The page may already have released this controller.
        }
        if (!isCurrent) return;

        if (attempt == playbackTargets.length - 1) {
          setState(() {
            _ready = false;
            _initializing = false;
            _playbackError = 'This video could not be played.';
          });
          debugPrint('Reel playback failed for ${media.id}: $error');
        } else {
          debugPrint('Reel RAM proxy failed; retrying the source URL.');
        }
      }
    }
  }

  void _retryPlayback() {
    _releaseController();
    if (!mounted) return;
    setState(() {
      _initializing = true;
      _playbackError = null;
    });
    unawaited(_continueRetryPlayback());
  }

  Future<void> _continueRetryPlayback() async {
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    _initializing = false;
    await _initialize();
  }

  void _releaseController() {
    final controller = _controller;
    _controller = null;
    _controllerGeneration++;
    _timelineTimer?.cancel();
    _playbackFeedbackTimer?.cancel();
    _playbackFeedbackVisible = false;
    _contentProgressTimer?.cancel();
    _contentProgressTimer = null;
    _warmingActiveReel = false;
    _ready = false;
    _initializing = false;
    _playbackError = null;
    _activeCaption = null;
    if (controller != null) {
      controller.removeListener(_updateActiveCaption);
      unawaited(controller.dispose().catchError((Object _) {}));
    }
  }

  void _syncPlayback() {
    final controller = _controller;
    if (!_ready || controller == null) return;
    final shouldPlay =
        widget.active &&
        _tickerEnabled &&
        _lifecycleResumed &&
        !_userPaused &&
        !_warmingActiveReel;
    final command = shouldPlay ? controller.play() : controller.pause();
    unawaited(command.catchError((Object _) {}));
    if (shouldPlay) {
      _startContentProgressUpdates();
    } else {
      _contentProgressTimer?.cancel();
      _contentProgressTimer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.active) unawaited(WakelockPlus.disable());
    _timelineTimer?.cancel();
    _playbackFeedbackTimer?.cancel();
    _contentProgressTimer?.cancel();
    final controller = _controller;
    _controller = null;
    _controllerGeneration++;
    if (controller != null) {
      controller.removeListener(_updateActiveCaption);
      unawaited(controller.dispose().catchError((Object _) {}));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _togglePlayback,
      child: Stack(
        fit: StackFit.expand,
        children: [
        ColoredBox(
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
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_video?.thumbnailUrl != null)
                        Image.network(
                          _video!.thumbnailUrl!,
                          fit: BoxFit.cover,
                          semanticLabel: _video!.altText,
                          errorBuilder: (context, error, stackTrace) =>
                              const _ReelVideoPlaceholder(),
                        )
                      else
                        const _ReelVideoPlaceholder(),
                      if (_initializing)
                        const Center(
                          child: CircularProgressIndicator(
                            color: Colors.white,
                          ),
                        ),
                      if (_playbackError != null)
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.play_circle_outline_rounded,
                                color: Colors.white,
                                size: 48,
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Video unavailable',
                                style: TextStyle(color: Colors.white),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: _retryPlayback,
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('Retry'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Colors.white70),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
        ),
        if (_ready && _playbackError != null)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black54,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.wifi_off_rounded,
                      color: Colors.white,
                      size: 42,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Connection interrupted',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Reconnect to continue playback.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: _retryPlayback,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Retry'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white70),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_warmingActiveReel)
          const Center(
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: Colors.white,
            ),
          )
        else if (_ready && _controller != null)
          ValueListenableBuilder<VideoPlayerValue>(
            valueListenable: _controller!,
            builder: (context, value, child) => value.isBuffering
                ? const Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        if (_supportsMidrollAds && _ready)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !_adOverlayVisible,
              child: Opacity(
                opacity: _adOverlayVisible ? 1 : 0,
                child: ColoredBox(
                  color: Colors.black,
                  child: _adDisplayContainer,
                ),
              ),
            ),
          ),
        if (widget.post.isLongVideo)
          Positioned(
            left: 14,
            top: MediaQuery.paddingOf(context).top + 62,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.58),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'LONG VIDEO',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  letterSpacing: .7,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        if (_adOverlayVisible)
          const Positioned(
            left: 0,
            right: 0,
            top: 12,
            child: SafeArea(
              child: Center(
                child: Text(
                  'Sponsored',
                  style: TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w800,
                  ),
                ),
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
        if (_userPaused && _ready && _controller != null)
          Center(
            child: IgnorePointer(
              child: Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.38),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 43,
                ),
              ),
            ),
          ),
        if (_ready && _controller != null)
          Center(
            child: IgnorePointer(
              child: AnimatedScale(
                scale: _playbackFeedbackVisible ? 1 : 0.82,
                duration: const Duration(milliseconds: 140),
                child: AnimatedOpacity(
                  opacity: _playbackFeedbackVisible ? 1 : 0,
                  duration: const Duration(milliseconds: 420),
                  child: Container(
                    width: 78,
                    height: 78,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.42),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      _playbackFeedbackWasPaused
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 48,
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (_ready && _controller != null && widget.active)
          Positioned(
            left: 14,
            right: 14,
            bottom: MediaQuery.paddingOf(context).bottom + 6,
            child: AnimatedOpacity(
              opacity: (_timelineVisible || _userPaused) ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              child: IgnorePointer(
                ignoring: !(_timelineVisible || _userPaused),
                child: _ReelPlaybackTimeline(
                  controller: _controller!,
                  showThumb: _timelineVisible || _userPaused,
                  onSeek: _seekToFraction,
                ),
              ),
            ),
          ),
        if (_busy)
          const Center(child: CircularProgressIndicator(color: Colors.white)),
        ],
      ),
    );
  }

  void _togglePlayback() {
    final controller = _controller;
    if (!_ready || controller == null || !widget.active || _adOverlayVisible) {
      return;
    }

    final wasPlaying = controller.value.isPlaying;
    _userPaused = wasPlaying;
    _timelineTimer?.cancel();
    if (wasPlaying) {
      _contentProgressTimer?.cancel();
      _contentProgressTimer = null;
    }
    _timelineVisible = true;
    _showPlaybackFeedback(paused: wasPlaying);
    _syncPlayback();
    if (!wasPlaying) _scheduleTimelineHide();
  }

  void _showPlaybackFeedback({required bool paused}) {
    _playbackFeedbackTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _playbackFeedbackWasPaused = paused;
      _playbackFeedbackVisible = true;
    });
    _playbackFeedbackTimer = Timer(const Duration(milliseconds: 620), () {
      if (!mounted) return;
      setState(() => _playbackFeedbackVisible = false);
    });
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
    await AppAdaptiveModal.show<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CommentsSheet(postId: widget.post.id),
    );
    if (!mounted) return;
    ref.invalidate(reelsFeedProvider);
    ref.invalidate(popularReelsProvider);
  }
}

class _ReelPlaybackTimeline extends StatelessWidget {
  const _ReelPlaybackTimeline({
    required this.controller,
    required this.showThumb,
    required this.onSeek,
  });

  final VideoPlayerController controller;
  final bool showThumb;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, child) {
        final durationMs = value.duration.inMilliseconds;
        if (durationMs <= 0) return const SizedBox(height: 24);

        final progress = (value.position.inMilliseconds / durationMs)
            .clamp(0.0, 1.0)
            .toDouble();
        final bufferedRanges = value.buffered
            .map(
              (range) => (
                start: (range.start.inMilliseconds / durationMs)
                    .clamp(0.0, 1.0)
                    .toDouble(),
                end: (range.end.inMilliseconds / durationMs)
                    .clamp(0.0, 1.0)
                    .toDouble(),
              ),
            )
            .toList(growable: false);

        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            if (width <= 0) return const SizedBox(height: 24);
            double fractionFor(Offset position) =>
                (position.dx / width).clamp(0.0, 1.0).toDouble();

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) => onSeek(fractionFor(details.localPosition)),
              onHorizontalDragUpdate: (details) =>
                  onSeek(fractionFor(details.localPosition)),
              child: SizedBox(
                height: 24,
                child: CustomPaint(
                  painter: _ReelTimelinePainter(
                    progress: progress,
                    bufferedRanges: bufferedRanges,
                    showThumb: showThumb,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ReelTimelinePainter extends CustomPainter {
  const _ReelTimelinePainter({
    required this.progress,
    required this.bufferedRanges,
    required this.showThumb,
  });

  final double progress;
  final List<({double start, double end})> bufferedRanges;
  final bool showThumb;

  @override
  void paint(Canvas canvas, Size size) {
    const trackHeight = 3.0;
    final centerY = size.height / 2;
    const radius = Radius.circular(trackHeight);
    final trackRect = Rect.fromLTWH(
      0,
      centerY - trackHeight / 2,
      size.width,
      trackHeight,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(trackRect, radius),
      Paint()..color = Colors.white.withValues(alpha: 0.28),
    );

    final bufferPaint = Paint()..color = const Color(0xFFBFC5CE);
    for (final range in bufferedRanges) {
      final start = range.start * size.width;
      final end = range.end * size.width;
      if (end <= start) continue;
      final rect = Rect.fromLTWH(
        start,
        centerY - trackHeight / 2,
        end - start,
        trackHeight,
      );
      canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), bufferPaint);
    }

    final playedWidth = progress * size.width;
    if (playedWidth > 0) {
      final playedRect = Rect.fromLTWH(
        0,
        centerY - trackHeight / 2,
        playedWidth,
        trackHeight,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(playedRect, radius),
        Paint()..color = Colors.white,
      );
    }

    if (showThumb) {
      canvas.drawCircle(
        Offset(playedWidth, centerY),
        4.2,
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ReelTimelinePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.showThumb != showThumb ||
      oldDelegate.bufferedRanges != bufferedRanges;
}

class _ReelVideoPlaceholder extends StatelessWidget {
  const _ReelVideoPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Color(0xFF10141E),
      child: Center(
        child: Icon(
          Icons.play_circle_outline_rounded,
          color: Colors.white54,
          size: 58,
        ),
      ),
    );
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
