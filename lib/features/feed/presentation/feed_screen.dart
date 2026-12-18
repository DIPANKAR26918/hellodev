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
      onRefresh: _refresh,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: stories.when(
                  loading: () => const SizedBox(
                    height: 112,
                    child: Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                  error: (error, stackTrace) => const SizedBox.shrink(),
                  data: (items) => Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 7),
                    child: StoriesStrip(stories: items),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: Divider(height: 1)),
              SliverToBoxAdapter(
                child: _FeedModeSelector(
                  selectedMode: feedMode,
                  onChanged: _changeFeedMode,
                  onExplore: () => context.go(AppRoutes.explore),
                ),
              ),
              posts.when(
                loading: () => const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, stackTrace) => SliverToBoxAdapter(
                  child: _FeedStateMessage(
                    icon: Icons.cloud_off_rounded,
                    title: "Couldn't load the feed",
                    message: 'Pull down to retry.',
                    actionLabel: 'Retry',
                    onAction: () => _retryFeed(feedMode),
                  ),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    final message = switch (feedMode) {
                      'following' => 'Follow developers to see their work.',
                      'latest' => 'New posts will appear here.',
                      _ => 'Discover developers and projects.',
                    };
                    return SliverToBoxAdapter(
                      child: _FeedStateMessage(
                        icon: Icons.code_rounded,
                        title: 'No posts yet',
                        message: message,
                        actionLabel: 'Explore',
                        onAction: () => context.go(AppRoutes.explore),
                      ),
                    );
                  }

                  return SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 9, 12, 24),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final post = items[index];
                          return SocialPostCard(
                            post: post,
                            isOwnPost: post.authorId == currentUserId,
                          );
                        },
                        childCount: items.length,
                      ),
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
        const SnackBar(content: Text('Could not save your feed preference.')),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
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

    return InkWell(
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
            Container(
              height: 2,
              width: 38,
              decoration: BoxDecoration(
                color: selected ? colors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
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
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 42),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 38, color: colors.primary),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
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
