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

class _FeedScreenState extends ConsumerState<FeedScreen> {
  String? _selectedFeedMode;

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

    return RefreshIndicator(
      color: colors.primary,
      onRefresh: _refresh,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    border: Border(
                      bottom: BorderSide(
                        color: colors.outlineVariant.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                  child: stories.when(
                    loading: () => const _StoryStripSkeleton(),
                    error: (error, stackTrace) => const SizedBox(height: 8),
                    data: (items) => Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 2),
                      child: StoriesStrip(stories: items),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: _FeedModeSelector(
                  selectedMode: feedMode,
                  onChanged: _changeFeedMode,
                  onExplore: () => context.go(AppRoutes.explore),
                ),
              ),
              posts.when(
                loading: () => SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 24),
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
                    message: 'Pull to retry.',
                    actionLabel: 'Retry',
                    onAction: () => _retryFeed(feedMode),
                  ),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    final message = switch (feedMode) {
                      'following' => 'Follow builders to fill your feed.',
                      'latest' => 'Fresh posts will show up here.',
                      _ => 'Find people building things.',
                    };
                    return SliverToBoxAdapter(
                      child: _FeedStateMessage(
                        icon: Icons.explore_outlined,
                        title: 'A little quiet here',
                        message: message,
                        actionLabel: 'Explore',
                        onAction: () => context.go(AppRoutes.explore),
                      ),
                    );
                  }

                  return SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 14, 12, 24),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final post = items[index];
                        return SocialPostCard(
                          post: post,
                          isOwnPost: post.authorId == currentUserId,
                          compact: true,
                        );
                      }, childCount: items.length),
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

  void _retryFeed(String mode) {
    switch (mode) {
      case 'latest':
        ref.invalidate(latestFeedProvider);
        break;
      case 'following':
        ref.invalidate(homeFeedProvider(true));
        break;
      default:
        ref.invalidate(recommendedFeedProvider);
        break;
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(storiesProvider);
    final mode =
        _selectedFeedMode ??
        ref
            .read(feedPreferencesProvider)
            .when(
              data: (value) => value.defaultFeedMode,
              loading: () => 'recommended',
              error: (error, stackTrace) => 'recommended',
            );

    switch (mode) {
      case 'latest':
        ref.invalidate(latestFeedProvider);
        await Future.wait([
          ref.read(storiesProvider.future),
          ref.read(latestFeedProvider.future),
        ]);
        break;
      case 'following':
        ref.invalidate(homeFeedProvider(true));
        await Future.wait([
          ref.read(storiesProvider.future),
          ref.read(homeFeedProvider(true).future),
        ]);
        break;
      default:
        ref.invalidate(recommendedFeedProvider);
        await Future.wait([
          ref.read(storiesProvider.future),
          ref.read(recommendedFeedProvider.future),
        ]);
        break;
    }
  }
}

class _FeedModeSelector extends StatelessWidget {
  const _FeedModeSelector({
    required this.selectedMode,
    required this.onChanged,
    required this.onExplore,
  });

  final String selectedMode;
  final ValueChanged<String> onChanged;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeTab(
              label: 'For you',
              selected: selectedMode == 'recommended',
              onTap: () => onChanged('recommended'),
            ),
          ),
          Expanded(
            child: _ModeTab(
              label: 'Following',
              selected: selectedMode == 'following',
              onTap: () => onChanged('following'),
            ),
          ),
          Expanded(
            child: _ModeTab(
              label: 'Latest',
              selected: selectedMode == 'latest',
              onTap: () => onChanged('latest'),
            ),
          ),
          IconButton(
            tooltip: 'Explore',
            onPressed: onExplore,
            icon: const Icon(Icons.search_rounded),
            visualDensity: VisualDensity.compact,
            color: colors.onSurfaceVariant,
          ),
        ],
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
          height: 48,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                height: 2.5,
                width: selected ? 34 : 12,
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

class _StoryStripSkeleton extends StatelessWidget {
  const _StoryStripSkeleton();

  @override
  Widget build(BuildContext context) {
    final skeleton = Theme.of(context).colorScheme.surfaceContainerHighest;

    return SizedBox(
      height: 104,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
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
                  const SizedBox(height: 7),
                  line(76, 8),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          line(148, 11),
          const SizedBox(height: 10),
          line(double.infinity, 8),
          const SizedBox(height: 7),
          line(220, 8),
          const SizedBox(height: 17),
          Container(
            height: 150,
            decoration: BoxDecoration(
              color: skeleton,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              line(40, 9),
              const SizedBox(width: 22),
              line(36, 9),
              const SizedBox(width: 22),
              line(35, 9),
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
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 54),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(17),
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
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: onAction,
            icon: Icon(
              actionLabel == 'Retry'
                  ? Icons.refresh_rounded
                  : Icons.explore_outlined,
              size: 18,
            ),
            label: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}
