import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../social/application/social_providers.dart';
import '../../social/presentation/social_widgets.dart';

class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}


class _HomeBootstrapLoading extends StatelessWidget {
  const _HomeBootstrapLoading();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/icons/hellodev-mark.webp',
            width: 48,
            height: 48,
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: 92,
            child: LinearProgressIndicator(
              minHeight: 2.5,
              color: colors.primary,
              backgroundColor: colors.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeBootstrapError extends StatelessWidget {
  const _HomeBootstrapError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 36),
            const SizedBox(height: 12),
            const Text('HelloDev could not load your Home.'),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

enum _FeedTypeFilter {
  all(null, 'All'),
  buildLog('build_log', 'Build logs'),
  showcase('project_showcase', 'Showcases'),
  collab('collaboration_request', 'Collab'),
  discussion('technical_discussion', 'Discussions');

  const _FeedTypeFilter(this.postType, this.label);

  final String? postType;
  final String label;
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  String? _selectedFeedMode;
  _FeedTypeFilter _typeFilter = _FeedTypeFilter.all;

  @override
  Widget build(BuildContext context) {
    final landingAsync = ref.watch(homeLandingProvider);
    if (landingAsync.isLoading && !landingAsync.hasValue) {
      return const _HomeBootstrapLoading();
    }
    if (landingAsync.hasError && !landingAsync.hasValue) {
      return _HomeBootstrapError(
        onRetry: () => ref.invalidate(homeLandingProvider),
      );
    }

    final home = landingAsync.value;
    if (home == null) {
      return _HomeBootstrapError(
        onRetry: () => ref.invalidate(homeLandingProvider),
      );
    }
    final colors = Theme.of(context).colorScheme;
    final stories = AsyncData(home.stories);
    final feedMode = _selectedFeedMode ?? home.feedMode;
    final posts = feedMode == home.feedMode
        ? AsyncData(home.posts)
        : switch (feedMode) {
            'latest' => ref.watch(latestFeedProvider),
            'following' => ref.watch(homeFeedProvider(true)),
            _ => ref.watch(recommendedFeedProvider),
          };
    final currentUserId = ref.watch(socialRepositoryProvider)?.currentUserId;
    final profile = home.profile;

    return RefreshIndicator(
      color: colors.primary,
      onRefresh: _refresh,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              const SliverToBoxAdapter(child: _DeveloperToolsStrip()),
              SliverToBoxAdapter(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    border: Border(
                      bottom: BorderSide(
                        color: colors.outlineVariant.withValues(alpha: 0.42),
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 13, 18, 2),
                        child: Row(
                          children: [
                            Text(
                              'Your circle',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(
                                    color: colors.onSurface,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.15,
                                  ),
                            ),
                            const Spacer(),
                            Text(
                              'STORIES',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: colors.onSurfaceVariant,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 9.5,
                                    letterSpacing: 1.15,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      stories.when(
                        loading: () => const _StoryStripSkeleton(),
                        error: (error, stackTrace) =>
                            _StoryStripError(onRetry: _retryStories),
                        data: (items) => StoriesStrip(stories: items, profile: profile),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: _HomeComposer(
                  avatarUrl: profile?.avatarUrl,
                  displayName: profile?.displayName ?? 'Developer',
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _PinnedFeedHeaderDelegate(
                  height: 54,
                  child: _FeedModeBar(
                    selectedMode: feedMode,
                    selectedFilter: _typeFilter,
                    onModeChanged: _changeFeedMode,
                    onFilter: _showFilterSheet,
                  ),
                ),
              ),
              posts.when(
                loading: () => const SliverToBoxAdapter(
                  child: Column(
                    children: [_FeedPostSkeleton(), _FeedPostSkeleton()],
                  ),
                ),
                error: (error, stackTrace) => SliverToBoxAdapter(
                  child: _FeedStateMessage(
                    icon: Icons.wifi_off_rounded,
                    title: "Couldn't load posts",
                    message: 'Pull down to retry.',
                    actionLabel: 'Retry',
                    actionIcon: Icons.refresh_rounded,
                    onAction: _retryFeed,
                  ),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    final message = switch (feedMode) {
                      'following' =>
                        'Follow builders in Explore to fill your feed.',
                      'latest' =>
                        'Fresh build logs, demos, and collab calls will show up here.',
                      _ => 'Find people building things and join the feed.',
                    };
                    return SliverToBoxAdapter(
                      child: _FeedStateMessage(
                        icon: Icons.explore_outlined,
                        title: 'A little quiet here',
                        message: message,
                        actionLabel: 'Explore',
                        actionIcon: Icons.explore_outlined,
                        onAction: () => context.go(AppRoutes.explore),
                        secondaryLabel: 'Share a build',
                        onSecondaryAction: () => context.go(AppRoutes.create),
                      ),
                    );
                  }

                  final filteredItems = _typeFilter.postType == null
                      ? items
                      : items
                            .where(
                              (post) => post.postType == _typeFilter.postType,
                            )
                            .toList(growable: false);

                  if (filteredItems.isEmpty) {
                    return SliverToBoxAdapter(
                      child: _FeedStateMessage(
                        icon: Icons.tune_rounded,
                        title: 'No ${_typeFilter.label.toLowerCase()} yet',
                        message:
                            'Try another feed filter or share the first one with builders.',
                        actionLabel: 'Clear filter',
                        actionIcon: Icons.filter_alt_off_outlined,
                        onAction: () =>
                            setState(() => _typeFilter = _FeedTypeFilter.all),
                        secondaryLabel: 'Create post',
                        onSecondaryAction: () => context.go(AppRoutes.create),
                      ),
                    );
                  }

                  return SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final post = filteredItems[index];
                      return SocialPostCard(
                        key: ValueKey('home-post-${post.id}'),
                        post: post,
                        isOwnPost: post.authorId == currentUserId,
                        compact: true,
                        feedStyle: true,
                      );
                    }, childCount: filteredItems.length),
                  );
                },
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _changeFeedMode(String mode) async {
    setState(() => _selectedFeedMode = mode);
    try {
      await ref.read(socialRepositoryProvider)?.updateDefaultFeedMode(mode);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save feed preference.')),
      );
    }
  }

  Future<void> _showFilterSheet() async {
    final selected = await showModalBottomSheet<_FeedTypeFilter>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _FeedFilterSheet(selectedFilter: _typeFilter),
    );
    if (selected != null && mounted) {
      setState(() => _typeFilter = selected);
    }
  }

  Future<void> _retryStories() async {
    ref.invalidate(homeLandingProvider);
    try {
      await ref.read(homeLandingProvider.future);
    } catch (_) {
      // Keep the retry action available when the request still fails.
    }
  }

  Future<void> _retryFeed() async {
    final mode =
        _selectedFeedMode ??
        ref.read(homeLandingProvider).value?.feedMode ??
        'recommended';
    final retry = switch (mode) {
      'latest' => ref.refresh(latestFeedProvider.future),
      'following' => ref.refresh(homeFeedProvider(true).future),
      _ => ref.refresh(recommendedFeedProvider.future),
    };
    try {
      await retry;
    } catch (_) {
      // Keep the retry action available when the request still fails.
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(homeLandingProvider);
    ref.invalidate(storiesProvider);
    ref.invalidate(recommendedFeedProvider);
    ref.invalidate(latestFeedProvider);
    ref.invalidate(homeFeedProvider(true));
    try {
      await ref.read(homeLandingProvider.future);
    } catch (_) {
      // The page retains its retry state when a refresh fails.
    }
  }
}


class _DeveloperToolsStrip extends StatelessWidget {
  const _DeveloperToolsStrip();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    const actions = <_DeveloperToolAction>[
      _DeveloperToolAction(
        label: 'Projects',
        description: 'Build with people',
        icon: Icons.rocket_launch_outlined,
        tab: 'projects',
      ),
      _DeveloperToolAction(
        label: 'Questions',
        description: 'Ask & answer',
        icon: Icons.forum_outlined,
        tab: 'help',
      ),
      _DeveloperToolAction(
        label: 'Challenges',
        description: 'Solve problems',
        icon: Icons.code_rounded,
        tab: 'missions',
      ),
      _DeveloperToolAction(
        label: 'Live',
        description: 'Join a room',
        icon: Icons.sensors_rounded,
        tab: 'live',
      ),
      _DeveloperToolAction(
        label: 'Rankings',
        description: 'See the ladder',
        icon: Icons.leaderboard_outlined,
        tab: 'ranks',
      ),
      _DeveloperToolAction(
        label: 'Search',
        description: 'Find developers',
        icon: Icons.search_rounded,
        tab: 'search',
      ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(17, 13, 17, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Explore HelloDev',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -.15,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => context.go(AppRoutes.explore),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text('All tools'),
              ),
            ],
          ),
          const SizedBox(height: 11),
          SizedBox(
            height: 76,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  for (final action in actions)
                    SizedBox(
                      width: 88,
                      child: _DeveloperToolItem(action: action),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: colors.outlineVariant.withValues(alpha: .75)),
        ],
      ),
    );
  }
}

class _DeveloperToolAction {
  const _DeveloperToolAction({
    required this.label,
    required this.description,
    required this.icon,
    required this.tab,
  });

  final String label;
  final String description;
  final IconData icon;
  final String tab;
}

class _DeveloperToolItem extends StatelessWidget {
  const _DeveloperToolItem({required this.action});

  final _DeveloperToolAction action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        if (action.tab == 'live') {
          context.go(AppRoutes.live);
        } else if (action.tab == 'search') {
          context.go(AppRoutes.search);
        } else {
          context.go('/explore?tab=${action.tab}');
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(action.icon, size: 22, color: colors.primary),
            const SizedBox(height: 5),
            Text(
              action.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              action.description,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontSize: 9.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PinnedFeedHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _PinnedFeedHeaderDelegate({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return SizedBox.expand(child: child);
  }

  @override
  bool shouldRebuild(covariant _PinnedFeedHeaderDelegate oldDelegate) {
    return oldDelegate.height != height || oldDelegate.child != child;
  }
}

class _HomeComposer extends StatelessWidget {
  const _HomeComposer({required this.avatarUrl, required this.displayName});

  final String? avatarUrl;
  final String displayName;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.42),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            AuthorAvatar(name: displayName, imageUrl: avatarUrl, radius: 19),
            const SizedBox(width: 11),
            Expanded(
              child: Material(
                color: colors.surfaceContainerHighest.withValues(alpha: 0.68),
                borderRadius: BorderRadius.circular(24),
                child: InkWell(
                  onTap: () => context.go(AppRoutes.create),
                  borderRadius: BorderRadius.circular(24),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            "What's on your workbench?",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                        Icon(
                          Icons.terminal_rounded,
                          size: 18,
                          color: colors.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Create a post',
              onPressed: () => context.go(AppRoutes.create),
              icon: Icon(
                Icons.add_circle_outline_rounded,
                color: colors.primary,
                size: 25,
              ),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedModeBar extends StatelessWidget {
  const _FeedModeBar({
    required this.selectedMode,
    required this.selectedFilter,
    required this.onModeChanged,
    required this.onFilter,
  });

  final String selectedMode;
  final _FeedTypeFilter selectedFilter;
  final ValueChanged<String> onModeChanged;
  final VoidCallback onFilter;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final forYouSelected = selectedMode != 'following';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.55),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(17, 0, 10, 0),
        child: Row(
          children: [
            Expanded(
              child: _ModeTab(
                label: 'For you',
                selected: forYouSelected,
                onTap: () => onModeChanged('recommended'),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: _ModeTab(
                label: 'Following',
                selected: selectedMode == 'following',
                onTap: () => onModeChanged('following'),
              ),
            ),
            const SizedBox(width: 10),
            PopupMenuButton<String>(
              tooltip: 'Feed order',
              onSelected: onModeChanged,
              icon: Icon(
                Icons.swap_vert_rounded,
                color: selectedMode == 'latest'
                    ? colors.primary
                    : colors.onSurfaceVariant,
                size: 22,
              ),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'recommended',
                  child: Row(
                    children: [
                      const Expanded(child: Text('For you')),
                      if (selectedMode == 'recommended')
                        Icon(Icons.check_rounded, color: colors.primary),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'latest',
                  child: Row(
                    children: [
                      const Expanded(child: Text('Latest first')),
                      if (selectedMode == 'latest')
                        Icon(Icons.check_rounded, color: colors.primary),
                    ],
                  ),
                ),
              ],
            ),
            IconButton(
              tooltip: 'Filter posts',
              onPressed: onFilter,
              visualDensity: VisualDensity.compact,
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    Icons.tune_rounded,
                    size: 21,
                    color: selectedFilter == _FeedTypeFilter.all
                        ? colors.onSurfaceVariant
                        : colors.primary,
                  ),
                  if (selectedFilter != _FeedTypeFilter.all)
                    Positioned(
                      top: -2,
                      right: -3,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: colors.surface, width: 1.5),
                        ),
                        child: const SizedBox(width: 7, height: 7),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 54,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: selected ? colors.onSurface : colors.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(height: 10),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                height: 2.5,
                width: selected ? 34 : 0,
                decoration: BoxDecoration(
                  color: selected ? colors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeedFilterSheet extends StatelessWidget {
  const _FeedFilterSheet({required this.selectedFilter});

  final _FeedTypeFilter selectedFilter;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Tune your feed',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.45,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close filters',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              'Choose the kind of work you want to see.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            for (final filter in _FeedTypeFilter.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: _FeedFilterOption(
                  filter: filter,
                  selected: filter == selectedFilter,
                  onTap: () => Navigator.pop(context, filter),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FeedFilterOption extends StatelessWidget {
  const _FeedFilterOption({
    required this.filter,
    required this.selected,
    required this.onTap,
  });

  final _FeedTypeFilter filter;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Material(
      color: selected
          ? colors.primaryContainer.withValues(alpha: 0.72)
          : colors.surfaceContainerHighest.withValues(alpha: 0.38),
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  filter.label,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: selected
                        ? colors.onPrimaryContainer
                        : colors.onSurface,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                color: selected ? colors.primary : colors.onSurfaceVariant,
                size: 19,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StoryStripError extends StatelessWidget {
  const _StoryStripError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return SizedBox(
      height: 102,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Icon(
              Icons.cloud_off_rounded,
              color: colors.onSurfaceVariant,
              size: 21,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Stories unavailable',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Check your connection and retry.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StoryStripSkeleton extends StatelessWidget {
  const _StoryStripSkeleton();

  @override
  Widget build(BuildContext context) {
    final skeleton = Theme.of(context).colorScheme.surfaceContainerHighest;

    return SizedBox(
      height: 102,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        scrollDirection: Axis.horizontal,
        itemCount: 5,
        separatorBuilder: (context, index) => const SizedBox(width: 14),
        itemBuilder: (context, index) => Column(
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: skeleton,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(height: 7),
            Container(
              width: 42,
              height: 7,
              decoration: BoxDecoration(
                color: skeleton,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedPostSkeleton extends StatelessWidget {
  const _FeedPostSkeleton();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final skeleton = colors.surfaceContainerHighest;

    Widget line(double width, double height) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: skeleton,
          borderRadius: BorderRadius.circular(6),
        ),
      );
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.62),
          ),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: skeleton,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 11),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  line(118, 10),
                  const SizedBox(height: 8),
                  line(82, 8),
                ],
              ),
            ],
          ),
          const SizedBox(height: 19),
          line(250, 14),
          const SizedBox(height: 10),
          line(double.infinity, 9),
          const SizedBox(height: 7),
          line(210, 9),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            height: 188,
            decoration: BoxDecoration(
              color: skeleton,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              line(38, 10),
              const SizedBox(width: 24),
              line(38, 10),
              const SizedBox(width: 24),
              line(38, 10),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeedStateMessage extends StatelessWidget {
  const _FeedStateMessage({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.actionIcon,
    required this.onAction,
    this.secondaryLabel,
    this.onSecondaryAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final IconData actionIcon;
  final VoidCallback onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, size: 25, color: colors.primary),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.tonalIcon(
                onPressed: onAction,
                icon: Icon(actionIcon, size: 18),
                label: Text(actionLabel),
              ),
              if (secondaryLabel != null && onSecondaryAction != null)
                OutlinedButton.icon(
                  onPressed: onSecondaryAction,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(secondaryLabel!),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
