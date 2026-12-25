import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/layout/app_responsive.dart';
import '../../../app/router/app_routes.dart';
import '../../create/application/creator_tools_providers.dart';
import '../../social/application/social_providers.dart';
import '../../social/domain/social_models.dart';
import '../../social/presentation/social_widgets.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final results = _query.isEmpty
        ? null
        : ref.watch(creatorSearchProvider(_query));

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: AppResponsive.isDesktopWeb(context) ? 1120 : 820),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Explore',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _searchController,
                      onChanged: (value) =>
                          setState(() => _query = value.trim()),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search by username',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_query.isEmpty)
              const SliverToBoxAdapter(child: _TopicInterestSection()),
            if (_query.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Center(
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
                          child: Icon(
                            Icons.travel_explore_rounded,
                            color: colors.onPrimaryContainer,
                            size: 26,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Find your people.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          'Search by username or browse topics.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              results!.when(
                loading: () => const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, stackTrace) => SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Text(
                      'Could not search developers. Try again.',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ),
                ),
                data: (creators) {
                  if (creators.isEmpty) {
                    return SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text(
                          'No public match for “$_query” yet.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      ),
                    );
                  }
                  return SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 25),
                    sliver: AppResponsive.isDesktopWeb(context)
                        ? SliverGrid(
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 520,
                                  mainAxisExtent: 124,
                                  crossAxisSpacing: 13,
                                  mainAxisSpacing: 11,
                                ),
                            delegate: SliverChildBuilderDelegate(
                              (context, index) => DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colors.surface,
                                  borderRadius: BorderRadius.circular(15),
                                  border: Border.all(
                                    color: colors.outlineVariant,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 5,
                                  ),
                                  child: _CreatorResultTile(
                                    creator: creators[index],
                                    query: _query,
                                  ),
                                ),
                              ),
                              childCount: creators.length,
                            ),
                          )
                        : SliverList.separated(
                            itemCount: creators.length,
                            separatorBuilder: (context, index) =>
                                Divider(height: 1, color: colors.outlineVariant),
                            itemBuilder: (context, index) => _CreatorResultTile(
                              creator: creators[index],
                              query: _query,
                            ),
                          ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _TopicInterestSection extends ConsumerWidget {
  const _TopicInterestSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topics = ref.watch(creatorTopicsProvider);
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Topics you follow',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            'Choose the technologies and areas you want in your For You feed.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 11),
          topics.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            error: (error, stackTrace) => Row(
              children: [
                Expanded(
                  child: Text(
                    'Topics could not load right now.',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ),
                TextButton(
                  onPressed: () => ref.invalidate(creatorTopicsProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
            data: (items) => Wrap(
              spacing: 8,
              runSpacing: 7,
              children: [
                for (final topic in items)
                  FilterChip(
                    label: Text(topic.label),
                    selected: topic.isFollowed,
                    onSelected: (_) async {
                      final repository = ref.read(socialRepositoryProvider);
                      if (repository == null) return;
                      try {
                        await repository.toggleTopicFollow(
                          topic.id,
                          currentlyFollowing: topic.isFollowed,
                        );
                        ref.invalidate(creatorTopicsProvider);
                        ref.invalidate(recommendedFeedProvider);
                      } catch (_) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Could not update followed topics.'),
                          ),
                        );
                      }
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CreatorResultTile extends ConsumerStatefulWidget {
  const _CreatorResultTile({required this.creator, required this.query});

  final SocialCreator creator;
  final String query;

  @override
  ConsumerState<_CreatorResultTile> createState() => _CreatorResultTileState();
}

class _CreatorResultTileState extends ConsumerState<_CreatorResultTile> {
  late bool _following = widget.creator.isFollowing;
  bool _pending = false;

  @override
  void didUpdateWidget(covariant _CreatorResultTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.creator.id != widget.creator.id ||
        oldWidget.creator.isFollowing != widget.creator.isFollowing) {
      _following = widget.creator.isFollowing;
    }
  }

  @override
  Widget build(BuildContext context) {
    final creator = widget.creator;
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          InkWell(
            onTap: () => context.push(
              AppRoutes.publicProfilePath(creator.id),
            ),
            customBorder: const CircleBorder(),
            child: AuthorAvatar(
              name: creator.displayName,
              imageUrl: creator.avatarUrl,
              radius: 25,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () => context.push(
                    AppRoutes.publicProfilePath(creator.id),
                  ),
                  child: Text(
                    creator.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '@${creator.username}${creator.isPrivate ? ' · Private' : ''}',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
                if (creator.bio.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    creator.bio,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton(
            onPressed: _pending ? null : _toggleFollow,
            child: _pending
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_following ? 'Following' : 'Follow'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleFollow() async {
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) return;
    final previous = _following;
    setState(() {
      _pending = true;
      _following = !previous;
    });
    try {
      final state = await repository.toggleFollow(widget.creator.id);
      if (!mounted) return;
      setState(() {
        _following = state == 'accepted';
        _pending = false;
      });
      ref.invalidate(creatorSearchProvider(widget.query));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _following = previous;
        _pending = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update follow status.')),
      );
    }
  }
}
