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
    final reels = ref.watch(popularReelsProvider);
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
                child: _HomeIntro(
                  onCreate: () => context.go(AppRoutes.create),
                  onExplore: () => context.go(AppRoutes.explore),
                ),
              ),
              SliverToBoxAdapter(child: _StoriesSection(stories: stories)),
              reels.when(
                loading: () =>
                    const SliverToBoxAdapter(child: SizedBox(height: 4)),
                error: (error, stackTrace) =>
                    const SliverToBoxAdapter(child: SizedBox.shrink()),
                data: (items) => items.isEmpty
                    ? const SliverToBoxAdapter(child: SizedBox.shrink())
                    : SliverToBoxAdapter(
                        child: _ReelsSpotlight(posts: items.take(8).toList()),
                      ),
              ),
              SliverToBoxAdapter(
                child: _FeedModeSelector(
                  selectedMode: feedMode,
                  onChanged: _changeFeedMode,
                  onTune: () => context.go(AppRoutes.explore),
                ),
              ),
              SliverToBoxAdapter(
                child: _SectionHeading(
                  title: switch (feedMode) {
                    'latest' => 'Latest from the community',
                    'following' => 'From your circle',
                    _ => 'Picked for your interests',
                  },
                  subtitle: switch (feedMode) {
                    'latest' =>
                      'A chronological stream of recent developer updates.',
                    'following' => 'The newest work from people you follow.',
                    _ => 'Fresh work, followed topics and creators you enjoy.',
                  },
                ),
              ),
              posts.when(
                loading: () => const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, stackTrace) => SliverToBoxAdapter(
                  child: _FeedEmptyState(
                    title: 'Your feed could not load.',
                    description: 'Check your connection and try refreshing.',
                    actionLabel: 'Retry',
                    onAction: () => _retryFeed(feedMode),
                  ),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return SliverToBoxAdapter(
                      child: _FeedEmptyState(
                        title: switch (feedMode) {
                          'following' => 'Your circle is quiet for now.',
                          'latest' => 'No recent updates yet.',
                          _ => 'Your feed is ready to learn your interests.',
                        },
                        description: switch (feedMode) {
                          'following' =>
                            'Follow developers whose work you want to keep up with.',
                          'latest' =>
                            'New posts from the community will appear here as they are published.',
                          _ =>
                            'Follow topics in Explore and tell HelloDev what you do not want to see.',
                        },
                        actionLabel: feedMode == 'following'
                            ? 'Explore builders'
                            : feedMode == 'latest'
                            ? 'Explore topics'
                            : 'Choose topics',
                        onAction: () => context.go(AppRoutes.explore),
                      ),
                    );
                  }

                  return SliverPadding(
                    padding: const EdgeInsets.fromLTRB(14, 3, 14, 28),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final post = items[index];
                        return SocialPostCard(
                          post: post,
                          isOwnPost: post.authorId == currentUserId,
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
    ref.invalidate(popularReelsProvider);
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
          ref.read(popularReelsProvider.future),
          ref.read(latestFeedProvider.future),
        ]);
        break;
      case 'following':
        ref.invalidate(homeFeedProvider(true));
        await Future.wait([
          ref.read(storiesProvider.future),
          ref.read(popularReelsProvider.future),
          ref.read(homeFeedProvider(true).future),
        ]);
        break;
      default:
        ref.invalidate(recommendedFeedProvider);
        await Future.wait([
          ref.read(storiesProvider.future),
          ref.read(popularReelsProvider.future),
          ref.read(recommendedFeedProvider.future),
        ]);
        break;
    }
  }
}

class _HomeIntro extends StatelessWidget {
  const _HomeIntro({required this.onCreate, required this.onExplore});

  final VoidCallback onCreate;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 21, 18, 13),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your developer circle',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.65,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'See what people are building today.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Explore developers',
            onPressed: onExplore,
            icon: const Icon(Icons.search_rounded),
            style: IconButton.styleFrom(
              backgroundColor: colors.surface,
              side: BorderSide(color: colors.outlineVariant),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Create a post',
            onPressed: onCreate,
            icon: const Icon(Icons.add_rounded),
            style: IconButton.styleFrom(
              backgroundColor: colors.primaryContainer,
              foregroundColor: colors.onPrimaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}

class _StoriesSection extends StatelessWidget {
  const _StoriesSection({required this.stories});

  final AsyncValue<List<SocialStory>> stories;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.only(top: 11, bottom: 5),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.7)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15),
            child: Row(
              children: [
                Text(
                  'Stories',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
                ),
                const Spacer(),
                Text(
                  '24 hours',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          stories.when(
            loading: () => const SizedBox(
              height: 78,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            error: (error, stackTrace) => const SizedBox(
              height: 78,
              child: Center(child: Text('Stories are unavailable right now.')),
            ),
            data: (items) => StoriesStrip(stories: items),
          ),
        ],
      ),
    );
  }
}

class _FeedModeSelector extends StatelessWidget {
  const _FeedModeSelector({
    required this.selectedMode,
    required this.onChanged,
    required this.onTune,
  });

  final String selectedMode;
  final ValueChanged<String> onChanged;
  final VoidCallback onTune;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(17, 7, 17, 17),
      child: Row(
        children: [
          _ModeTab(
            label: 'For you',
            selected: selectedMode == 'recommended',
            onTap: () => onChanged('recommended'),
          ),
          const SizedBox(width: 7),
          _ModeTab(
            label: 'Latest',
            selected: selectedMode == 'latest',
            onTap: () => onChanged('latest'),
          ),
          const SizedBox(width: 7),
          _ModeTab(
            label: 'Following',
            selected: selectedMode == 'following',
            onTap: () => onChanged('following'),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Tune topics',
            onPressed: onTune,
            icon: const Icon(Icons.tune_rounded, size: 19),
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
    return Material(
      color: selected ? colors.primaryContainer : colors.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: selected
                  ? colors.onPrimaryContainer
                  : colors.onSurfaceVariant,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _ReelsSpotlight extends StatelessWidget {
  const _ReelsSpotlight({required this.posts});

  final List<SocialPost> posts;

  @override
  Widget build(BuildContext context) {
    if (posts.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 0, 17, 10),
            child: Row(
              children: [
                const Icon(Icons.play_circle_outline_rounded, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Reels from the community',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => context.go(AppRoutes.reels),
                  child: const Text('See all'),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 190,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 17),
              itemCount: posts.length,
              separatorBuilder: (context, index) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final post = posts[index];
                final media = post.media.isEmpty ? null : post.media.first;
                return SizedBox(
                  width: 126,
                  child: InkWell(
                    onTap: () =>
                        context.push('${AppRoutes.reels}?postId=${post.id}'),
                    borderRadius: BorderRadius.circular(15),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (media?.thumbnailUrl != null)
                            Image.network(
                              media!.thumbnailUrl!,
                              fit: BoxFit.cover,
                            )
                          else if (media != null &&
                              media.mediaType == SocialMediaType.image)
                            Image.network(media.url, fit: BoxFit.cover)
                          else
                            const ColoredBox(
                              color: Color(0xFF14213D),
                              child: Center(
                                child: Icon(
                                  Icons.code_rounded,
                                  size: 34,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Color(0xD9000000)],
                              ),
                            ),
                          ),
                          const Center(
                            child: Icon(
                              Icons.play_circle_fill_rounded,
                              size: 39,
                              color: Colors.white,
                            ),
                          ),
                          Positioned(
                            left: 9,
                            right: 8,
                            bottom: 9,
                            child: Text(
                              post.authorDisplayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(17, 2, 17, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedEmptyState extends StatelessWidget {
  const _FeedEmptyState({
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String description;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 410),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(19),
                ),
                child: Icon(
                  Icons.dynamic_feed_rounded,
                  color: colors.onPrimaryContainer,
                  size: 29,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 7),
              Text(
                description,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 15),
              FilledButton(onPressed: onAction, child: Text(actionLabel)),
            ],
          ),
        ),
      ),
    );
  }
}
