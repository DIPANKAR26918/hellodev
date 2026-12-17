import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../app/theme/app_colors.dart';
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
        final isWide = constraints.maxWidth >= 1020;
        final feed = _buildFeed(posts, currentUserId);

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1160),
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
                          child: SingleChildScrollView(child: _FeedSidebar()),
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
            child: _ComposerPrompt(onTap: () => context.go(AppRoutes.create)),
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
              icon: Icons.wifi_off_rounded,
              title: 'Your feed could not load.',
              description:
                  'Check your connection and try again. Your published posts are still safe.',
              actionLabel: 'Refresh feed',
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
                      ? 'A good community starts with a first post.'
                      : 'Nothing here yet.',
                  description: _selectedType == null
                      ? 'Share what you are building, a lesson you learned, or a problem the community can help you solve.'
                      : 'There are no posts in this format yet. Be the first to start the conversation.',
                  actionLabel: 'Create a post',
                  onAction: () => context.go(AppRoutes.create),
                );
              }

              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(0, 3, 0, 32),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final post = visiblePosts[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 15),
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

    return LayoutBuilder(
      builder: (context, constraints) {
        final showArtwork = constraints.maxWidth >= 560;

        return Padding(
          padding: const EdgeInsets.fromLTRB(2, 26, 0, 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: AppColors.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'THE DEVELOPER COMMUNITY',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.05,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Community',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.9,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Ideas, experiments and progress from people who build.',
                      maxLines: showArtwork ? 2 : 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              if (showArtwork) ...[
                const SizedBox(width: 8),
                Container(
                  width: 138,
                  height: 92,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: Image.asset(
                      'assets/images/community-illustration.webp',
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 5),
              IconButton(
                tooltip: 'Refresh feed',
                onPressed: onRefresh,
                style: IconButton.styleFrom(
                  backgroundColor: colors.surface,
                  side: BorderSide(color: colors.outlineVariant),
                  fixedSize: const Size(42, 42),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
            ],
          ),
        );
      },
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
      padding: const EdgeInsets.only(bottom: 23),
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(17),
          child: Container(
            padding: const EdgeInsets.fromLTRB(15, 14, 14, 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Image.asset(
                    'assets/icons/code.webp',
                    width: 23,
                    height: 23,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'What are you working on?',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Share a build log, project or question',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: onTap,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Post'),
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
      (null, 'Everything'),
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
                  letterSpacing: -0.25,
                ),
              ),
              const Spacer(),
              Icon(
                Icons.schedule_rounded,
                size: 15,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 5),
              Text(
                'Recent',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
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

class _FeedSidebar extends StatelessWidget {
  const _FeedSidebar();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(top: 32, bottom: 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(19),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1B2F68), Color(0xFF365FE8)],
              ),
              borderRadius: BorderRadius.circular(19),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.rocket_launch_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(height: 17),
                Text(
                  'Build in public.',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.55,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  'The best work has a story. Share the rough edges, the breakthroughs and what you learned.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.84),
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 17),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => context.go(AppRoutes.create),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.brandDark,
                      minimumSize: const Size(0, 43),
                    ),
                    icon: const Icon(Icons.edit_rounded, size: 17),
                    label: const Text('Write an update'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 15),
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
                  'MAKE IT USEFUL',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 15),
                const _FeedGuideline(
                  icon: Icons.lightbulb_outline_rounded,
                  title: 'Add context',
                  description: 'What were you trying to solve?',
                ),
                const SizedBox(height: 15),
                const _FeedGuideline(
                  icon: Icons.terminal_rounded,
                  title: 'Show the process',
                  description: 'Share decisions, not only results.',
                ),
                const SizedBox(height: 15),
                const _FeedGuideline(
                  icon: Icons.question_answer_outlined,
                  title: 'Invite feedback',
                  description: 'Ask a clear, specific question.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 15),
          Container(
            padding: const EdgeInsets.all(17),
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
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 12),
                for (final type in DeveloperPostType.values) ...[
                  Row(
                    children: [
                      Icon(
                        _postTypeIcon(type),
                        size: 17,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          type.label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (type != DeveloperPostType.values.last)
                    const SizedBox(height: 11),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedGuideline extends StatelessWidget {
  const _FeedGuideline({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: colors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.4,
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
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 48),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 410),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 66,
                  height: 66,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(icon, size: 30, color: colors.onPrimaryContainer),
                ),
                const SizedBox(height: 19),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.4,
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
                  const SizedBox(height: 21),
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
