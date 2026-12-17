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
    final currentUserId = ref
        .watch(supabaseClientProvider)
        ?.auth
        .currentUser
        ?.id;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 1120;
        final feed = _buildFeed(context, posts, currentUserId);

        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isWide ? 1180 : 820),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: isWide ? 28 : 16),
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: feed),
                        const SizedBox(width: 24),
                        const SizedBox(
                          width: 276,
                          child: SingleChildScrollView(
                            child: _CommunitySidebar(),
                          ),
                        ),
                      ],
                    )
                  : feed,
            ),
          ),
        );
      },
    );
  }

  Widget _buildFeed(
    BuildContext context,
    AsyncValue<List<DeveloperPost>> posts,
    String? currentUserId,
  ) {
    return RefreshIndicator(
      onRefresh: () async {
        final _ = await ref.refresh(postsFeedProvider.future);
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: _FeedHeader(
              onRefresh: () => ref.invalidate(postsFeedProvider),
            ),
          ),
          SliverToBoxAdapter(
            child: _ComposerPrompt(
              onTap: () => context.go(AppRoutes.create),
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
            error: (error, stackTrace) => _FeedMessage(
              icon: Icons.cloud_off_outlined,
              title: 'We could not reach the community.',
              description:
                  'Check your connection, then refresh the feed. Nothing you have published has been removed.',
              actionLabel: 'Try again',
              onAction: () => ref.invalidate(postsFeedProvider),
            ),
            data: (allPosts) {
              final visiblePosts = _selectedType == null
                  ? allPosts
                  : allPosts
                        .where((post) => post.type == _selectedType)
                        .toList(growable: false);

              if (visiblePosts.isEmpty) {
                return _FeedMessage(
                  icon: Icons.forum_outlined,
                  title: _selectedType == null
                      ? 'The conversation starts with you.'
                      : 'No posts in this format yet.',
                  description: _selectedType == null
                      ? 'Share a project, a small win, or a problem you are working through. Give other developers something real to respond to.'
                      : 'Try another format, or publish the first update in this category.',
                  actionLabel: 'Write the first post',
                  onAction: () => context.go(AppRoutes.create),
                );
              }

              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(0, 4, 0, 32),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final post = visiblePosts[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: DeveloperPostCard(
                        post: post,
                        isOwnPost: post.authorId == currentUserId,
                        onDelete: () => _deletePost(post),
                      ),
                    );
                  }, childCount: visiblePosts.length),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _deletePost(DeveloperPost post) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.delete_outline_rounded),
        title: const Text('Delete this post?'),
        content: const Text(
          'This removes the post from the community feed. This action cannot be undone.',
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Post deleted.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete the post: $error')),
      );
    }
  }
}

class _FeedHeader extends StatelessWidget {
  const _FeedHeader({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 26, 0, 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'HELLODEV  /  COMMUNITY',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.15,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  'Community',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'The work, ideas and questions moving developers forward.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Refresh feed',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
    );
  }
}

class _ComposerPrompt extends StatelessWidget {
  const _ComposerPrompt({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  child: const Icon(Icons.terminal_rounded, size: 22),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Have something to share?',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'A build update, a project or a question…',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: onTap,
                  icon: const Icon(Icons.edit_rounded, size: 17),
                  label: const Text('Write'),
                ),
              ],
            ),
          ),
        ),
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final filters = <(DeveloperPostType?, String)>[
      (null, 'All activity'),
      for (final type in DeveloperPostType.values) (type, type.label),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Latest activity',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              Icon(
                Icons.sort_rounded,
                size: 17,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 5),
              Text(
                'Newest first',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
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
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CommunitySidebar extends StatelessWidget {
  const _CommunitySidebar();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(top: 30, bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.code_rounded, color: colors.primary, size: 19),
                    const SizedBox(width: 8),
                    Text(
                      'The builder mindset',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'A useful community is built on real work. Share the process, not just the polished result.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 16),
                const _CommunityTip(
                  icon: Icons.bug_report_outlined,
                  title: 'Show the challenge',
                  description: 'Explain what you are trying to solve.',
                ),
                const SizedBox(height: 13),
                const _CommunityTip(
                  icon: Icons.terminal_rounded,
                  title: 'Share the build',
                  description: 'Include decisions, progress and lessons.',
                ),
                const SizedBox(height: 13),
                const _CommunityTip(
                  icon: Icons.forum_outlined,
                  title: 'Invite good feedback',
                  description: 'Ask a focused question when you need help.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'POST FORMATS',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 14),
                for (final type in DeveloperPostType.values) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        _postTypeIcon(type),
                        size: 18,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              type.label,
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _postTypeDescription(type),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (type != DeveloperPostType.values.last)
                    const SizedBox(height: 13),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CommunityTip extends StatelessWidget {
  const _CommunityTip({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: colors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 48),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(
                    icon,
                    size: 30,
                    color: colors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  description,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.55,
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: onAction,
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: Text(actionLabel!),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

IconData _postTypeIcon(DeveloperPostType type) {
  return switch (type) {
    DeveloperPostType.buildLog => Icons.terminal_rounded,
    DeveloperPostType.projectShowcase => Icons.rocket_launch_outlined,
    DeveloperPostType.technicalDiscussion => Icons.forum_outlined,
    DeveloperPostType.collaborationRequest => Icons.handshake_outlined,
  };
}

String _postTypeDescription(DeveloperPostType type) {
  return switch (type) {
    DeveloperPostType.buildLog => 'Progress notes from work in motion.',
    DeveloperPostType.projectShowcase => 'Projects, demos and things you shipped.',
    DeveloperPostType.technicalDiscussion => 'Questions, ideas and engineering lessons.',
    DeveloperPostType.collaborationRequest => 'Find people to build something with.',
  };
}
