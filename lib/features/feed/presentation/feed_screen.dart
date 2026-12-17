import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/providers/supabase_client_provider.dart';
import '../../posts/application/posts_providers.dart';
import '../../posts/domain/developer_post.dart';
import '../../posts/presentation/post_card.dart';

class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  DeveloperPostType? _selectedType;

  @override
  Widget build(BuildContext context) {
    final posts = ref.watch(postsFeedProvider);
    final currentUserId =
        ref.watch(supabaseClientProvider)?.auth.currentUser?.id;

    return RefreshIndicator(
      onRefresh: () async {
        await ref.refresh(postsFeedProvider.future);
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: _FeedHeader(
              onCreate: () => context.go(AppRoutes.create),
              onRefresh: () => ref.invalidate(postsFeedProvider),
            ),
          ),
          SliverToBoxAdapter(
            child: _PostFilters(
              selectedType: _selectedType,
              onSelected: (type) => setState(() => _selectedType = type),
            ),
          ),
          posts.when(
            loading: () => const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, stackTrace) => SliverFillRemaining(
              hasScrollBody: false,
              child: _FeedMessage(
                icon: Icons.cloud_off_outlined,
                title: 'The feed could not load.',
                description:
                    'Check your connection and try again. Your posts are safe.',
                actionLabel: 'Try again',
                onAction: () => ref.invalidate(postsFeedProvider),
              ),
            ),
            data: (allPosts) {
              final visiblePosts = _selectedType == null
                  ? allPosts
                  : allPosts
                        .where((post) => post.type == _selectedType)
                        .toList(growable: false);

              if (visiblePosts.isEmpty) {
                return SliverFillRemaining(
                  hasScrollBody: false,
                  child: _FeedMessage(
                    icon: Icons.forum_outlined,
                    title: _selectedType == null
                        ? 'Your feed starts here.'
                        : 'Nothing in this category yet.',
                    description: _selectedType == null
                        ? 'Share a build log, project, or useful lesson. Your next update can start the conversation.'
                        : 'Try another category, or publish the first post in this one.',
                    actionLabel: 'Create a post',
                    onAction: () => context.go(AppRoutes.create),
                  ),
                );
              }

              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final post = visiblePosts[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: DeveloperPostCard(
                          post: post,
                          isOwnPost: post.authorId == currentUserId,
                          onDelete: () => _deletePost(context, post),
                        ),
                      );
                    },
                    childCount: visiblePosts.length,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _deletePost(BuildContext context, DeveloperPost post) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.delete_outline_rounded),
        title: const Text('Delete this post?'),
        content: const Text(
          'This removes the post from the public feed. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep post'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete post'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final repository = ref.read(postsRepositoryProvider);
    if (repository == null) return;

    try {
      final deleted = await repository.deletePost(post.id);
      if (!mounted) return;

      if (!deleted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The post could not be deleted.')),
        );
        return;
      }

      ref.invalidate(postsFeedProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Post deleted.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete the post: $error')),
      );
    }
  }
}

class _FeedHeader extends StatelessWidget {
  const _FeedHeader({required this.onCreate, required this.onRefresh});

  final VoidCallback onCreate;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'THE DEVELOPER FEED',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'Build in public.',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Progress, projects, and ideas from the people who build.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.add_rounded),
                label: const Text('New post'),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Refresh feed',
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PostFilters extends StatelessWidget {
  const _PostFilters({required this.selectedType, required this.onSelected});

  final DeveloperPostType? selectedType;
  final ValueChanged<DeveloperPostType?> onSelected;

  @override
  Widget build(BuildContext context) {
    final filters = <(DeveloperPostType?, String)>[
      (null, 'All posts'),
      for (final type in DeveloperPostType.values) (type, type.label),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final filter in filters)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(filter.$2),
                  selected: selectedType == filter.$1,
                  onSelected: (_) => onSelected(filter.$1),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FeedMessage extends StatelessWidget {
  const _FeedMessage({
    required this.icon,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 48),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 38, color: colors.primary),
              const SizedBox(height: 15),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                description,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 18),
                FilledButton.tonal(
                  onPressed: onAction,
                  child: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
