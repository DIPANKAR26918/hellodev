import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../social/application/social_providers.dart';
import '../../social/domain/social_models.dart';
import '../../social/presentation/social_widgets.dart';

class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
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
    final colors = Theme.of(context).colorScheme;
    final stories = ref.watch(storiesProvider);
    final preferences = ref.watch(feedPreferencesProvider);
    final savedMode = preferences.when(
      data: (value) => value.defaultFeedMode,
      loading: () => 'recommended',
      error: (error, stackTrace) => 'recommended',
    );
    final feedMode = _selectedFeedMode ?? savedMode;
    final AsyncValue<List<SocialPost>> posts = switch (feedMode) {
      'latest' => ref.watch(latestFeedProvider),
      'following' => ref.watch(homeFeedProvider(true)),
      _ => ref.watch(recommendedFeedProvider),
    };
    final currentUserId = ref.watch(socialRepositoryProvider)?.currentUserId;

    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.35);
    final headerHeight = 50.0 * scale;

    return RefreshIndicator(
      color: colors.primary,
      onRefresh: _refresh,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    border: Border(
                      bottom: BorderSide(
                        color: colors.outlineVariant.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                  child: stories.when(
                    loading: () => const _StoryStripSkeleton(),
                    error: (error, stackTrace) =>
                        _StoryStripError(onRetry: _retryStories),
                    data: (items) => StoriesStrip(stories: items),
                  ),
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _PinnedFeedHeaderDelegate(
                  height: headerHeight,
                  child: _FeedModeBar(
                    selectedMode: feedMode,
                    onModeChanged: _changeFeedMode,
                    onExplore: () => context.go(AppRoutes.explore),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: _FeedTypeFilterRail(
                  selectedFilter: _typeFilter,
                  onFilterChanged: (filter) =>
                      setState(() => _typeFilter = filter),
                ),
              ),
              posts.when(
                loading: () => SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      const _FeedPostSkeleton(),
                      const _FeedPostSkeleton(),
                    ]),
                  ),
                ),
                error: (error, stackTrace) => SliverToBoxAdapter(
                  child: _FeedStateMessage(
                    icon: Icons.wifi_off_rounded,
                    title: "Couldn't load posts",
                    message: 'Pull down to retry.',
                    actionLabel: 'Retry',
                    actionIcon: Icons.refresh_rounded,
                    onAction: () => _retryFeed(feedMode),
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
                            'Switch back to All or share the first one with builders.',
                        actionLabel: 'Show all posts',
                        actionIcon: Icons.filter_alt_off_outlined,
                        onAction: () =>
                            setState(() => _typeFilter = _FeedTypeFilter.all),
                        secondaryLabel: 'Create post',
                        onSecondaryAction: () => context.go(AppRoutes.create),
                      ),
                    );
                  }

                  return SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final post = filteredItems[index];
                        return SocialPostCard(
                          post: post,
                          isOwnPost: post.authorId == currentUserId,
                          compact: true,
                        );
                      }, childCount: filteredItems.length),
                    ),
                  );
                },
              ),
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

  Future<void> _retryStories() async {
    try {
      final refreshedStories = await ref.refresh(storiesProvider.future);
      if (!mounted || refreshedStories.isEmpty) return;
    } catch (_) {
      // Keep the inline retry state visible when the request still fails.
    }
  }

  Future<List<SocialPost>> _refreshFeedForMode(String mode) {
    return switch (mode) {
      'latest' => ref.refresh(latestFeedProvider.future),
      'following' => ref.refresh(homeFeedProvider(true).future),
      _ => ref.refresh(recommendedFeedProvider.future),
    };
  }

  Future<void> _retryFeed(String mode) async {
    try {
      await Future.wait<Object?>([
        ref.refresh(storiesProvider.future),
        _refreshFeedForMode(mode),
      ]);
    } catch (_) {
      // Each failed provider keeps its own retry state on screen.
    }
  }

  Future<void> _refresh() async {
    final mode =
        _selectedFeedMode ??
        (ref
                .read(feedPreferencesProvider)
                .when(
                  data: (value) => value.defaultFeedMode,
                  loading: () => 'recommended',
                  error: (error, stackTrace) => 'recommended',
                ) ??
            'recommended');

    try {
      await Future.wait<Object?>([
        ref.refresh(storiesProvider.future),
        _refreshFeedForMode(mode),
      ]);
    } catch (_) {
      // A failed section shows its own retry action without breaking refresh.
    }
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

class _FeedModeBar extends StatelessWidget {
  const _FeedModeBar({
    required this.selectedMode,
    required this.onModeChanged,
    required this.onExplore,
  });

  final String selectedMode;
  final ValueChanged<String> onModeChanged;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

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
        padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
        child: Row(
          children: [
            Expanded(
              child: _ModeTab(
                label: 'For you',
                selected: selectedMode == 'recommended',
                onTap: () => onModeChanged('recommended'),
              ),
            ),
            Expanded(
              child: _ModeTab(
                label: 'Following',
                selected: selectedMode == 'following',
                onTap: () => onModeChanged('following'),
              ),
            ),
            Expanded(
              child: _ModeTab(
                label: 'Latest',
                selected: selectedMode == 'latest',
                onTap: () => onModeChanged('latest'),
              ),
            ),
            IconButton(
              tooltip: 'Explore',
              onPressed: onExplore,
              icon: const Icon(Icons.search_rounded, size: 21),
              visualDensity: VisualDensity.compact,
              color: colors.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedTypeFilterRail extends StatelessWidget {
  const _FeedTypeFilterRail({
    required this.selectedFilter,
    required this.onFilterChanged,
  });

  final _FeedTypeFilter selectedFilter;
  final ValueChanged<_FeedTypeFilter> onFilterChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.38),
          ),
        ),
      ),
      child: SizedBox(
        height: 46,
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(14, 5, 14, 6),
          scrollDirection: Axis.horizontal,
          itemCount: _FeedTypeFilter.values.length,
          separatorBuilder: (context, index) => const SizedBox(width: 7),
          itemBuilder: (context, index) {
            final filter = _FeedTypeFilter.values[index];
            return _FilterTypePill(
              label: filter.label,
              selected: filter == selectedFilter,
              onTap: () => onFilterChanged(filter),
            );
          },
        ),
      ),
    );
  }
}

class _FilterTypePill extends StatelessWidget {
  const _FilterTypePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          decoration: BoxDecoration(
            color: selected
                ? colors.primaryContainer
                : colors.surfaceContainerHighest.withValues(alpha: 0.32),
            border: Border.all(
              color: selected
                  ? colors.primary.withValues(alpha: 0.32)
                  : colors.outlineVariant.withValues(alpha: 0.62),
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: selected
                  ? colors.onPrimaryContainer
                  : colors.onSurfaceVariant,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              fontSize: 11.5,
            ),
          ),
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
          height: 42,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: selected ? colors.onSurface : colors.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                height: 2.5,
                width: selected ? 32 : 0,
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
          borderRadius: BorderRadius.circular(8),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.48),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: skeleton,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  line(112, 10),
                  const SizedBox(height: 6),
                  line(76, 8),
                ],
              ),
              const Spacer(),
              line(62, 22),
            ],
          ),
          const SizedBox(height: 14),
          line(170, 12),
          const SizedBox(height: 8),
          line(double.infinity, 9),
          const SizedBox(height: 6),
          line(220, 9),
          const SizedBox(height: 14),
          Container(
            height: 168,
            decoration: BoxDecoration(
              color: skeleton,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [line(48, 20), const SizedBox(width: 6), line(56, 20)]),
          const SizedBox(height: 12),
          Row(
            children: [
              line(36, 9),
              const SizedBox(width: 22),
              line(36, 9),
              const SizedBox(width: 22),
              line(36, 9),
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
