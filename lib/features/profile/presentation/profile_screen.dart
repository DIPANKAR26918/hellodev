import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/providers/supabase_client_provider.dart';
import '../../../shared/widgets/feature_empty_state.dart';
import '../../auth/application/auth_providers.dart';
import '../../social/application/social_providers.dart';
import '../../social/domain/social_models.dart';
import '../../social/presentation/social_widgets.dart';
import '../application/profile_providers.dart';
import '../domain/developer_profile.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(supabaseClientProvider) == null) {
      return const FeatureEmptyState(
        eyebrow: 'Profile',
        title: 'Give your work a home.',
        description:
            'Your profile brings together your introduction, skills and the projects you share with the community.',
        icon: Icons.person_outline_rounded,
        statusTitle: 'Developer identity is ready to connect',
        statusDescription:
            'Connect the Supabase project to create and manage your developer profile.',
      );
    }

    final profileAsync = ref.watch(currentDeveloperProfileProvider);
    return profileAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => _ProfileMessage(
        title: 'Could not load your profile.',
        description: 'Check your connection and try again.',
        onRetry: () => ref.invalidate(currentDeveloperProfileProvider),
      ),
      data: (profile) => profile == null
          ? _ProfileMessage(
              title: 'Your profile is being prepared.',
              description: 'Try again in a moment.',
              onRetry: () => ref.invalidate(currentDeveloperProfileProvider),
            )
          : _ProfileChannel(profile: profile),
    );
  }
}

class _ProfileChannel extends ConsumerStatefulWidget {
  const _ProfileChannel({required this.profile});

  final DeveloperProfile profile;

  @override
  ConsumerState<_ProfileChannel> createState() => _ProfileChannelState();
}

class _ProfileChannelState extends ConsumerState<_ProfileChannel> {
  bool _showReels = false;
  bool _refreshing = false;

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final stats = ref.watch(currentDeveloperProfileStatsProvider);
    final posts = ref.watch(profilePostsProvider(profile.id));
    final stories = ref.watch(storiesProvider);
    final ownStories = stories.maybeWhen(
      data: (items) =>
          items
              .where((story) => story.authorId == profile.id)
              .toList(growable: false)
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      orElse: () => const <SocialStory>[],
    );
    final activeStory = ownStories.isEmpty ? null : ownStories.first;
    final visiblePosts = posts.maybeWhen(
      data: (items) => items
          .where(
            (post) => _showReels
                ? post.format == SocialPostFormat.reel
                : post.format == SocialPostFormat.post,
          )
          .toList(growable: false),
      orElse: () => const <SocialPost>[],
    );

    return RefreshIndicator(
      onRefresh: _refresh,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: _ProfileTopBar(
                    username: profile.username,
                    onCreate: () => context.go(AppRoutes.create),
                    onSafety: () => context.push(AppRoutes.safetyCenter),
                    onSignOut: _signOut,
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: _ChannelBanner(
                    profile: profile,
                    stats: stats,
                    activeStory: activeStory,
                    onStoryTap: () {
                      if (activeStory == null) {
                        context.push('${AppRoutes.create}?mode=story');
                      } else {
                        context.push(AppRoutes.storyViewerPath(activeStory.id));
                      }
                    },
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              profile.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.5,
                              ),
                            ),
                          ),
                          if (profile.isPrivate)
                            Tooltip(
                              message: 'Private account',
                              child: Icon(
                                Icons.lock_outline_rounded,
                                size: 17,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '@${profile.username}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      if (profile.bio.trim().isNotEmpty) ...[
                        const SizedBox(height: 11),
                        Text(
                          profile.bio,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.45,
                          ),
                        ),
                      ],
                      if (profile.techStack.isNotEmpty) ...[
                        const SizedBox(height: 13),
                        _TechStackRow(items: profile.techStack),
                      ],
                      if (profile.githubUrl != null ||
                          profile.websiteUrl != null) ...[
                        const SizedBox(height: 13),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (profile.githubUrl != null &&
                                profile.githubUrl!.isNotEmpty)
                              _ProfileLinkChip(
                                label: 'GitHub',
                                icon: Icons.code_rounded,
                                value: profile.githubUrl!,
                              ),
                            if (profile.websiteUrl != null &&
                                profile.websiteUrl!.isNotEmpty)
                              _ProfileLinkChip(
                                label: 'Website',
                                icon: Icons.language_rounded,
                                value: profile.websiteUrl!,
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => context.go(AppRoutes.editProfile),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Edit profile'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.only(top: 18),
                sliver: SliverToBoxAdapter(
                  child: _ProfileContentTabs(
                    showReels: _showReels,
                    onChanged: (value) => setState(() => _showReels = value),
                  ),
                ),
              ),
              posts.when(
                loading: () => const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
                error: (error, stackTrace) => SliverToBoxAdapter(
                  child: _ProfileGridMessage(
                    icon: Icons.cloud_off_outlined,
                    title: 'Could not load your work.',
                    actionLabel: 'Try again',
                    onAction: () =>
                        ref.invalidate(profilePostsProvider(profile.id)),
                  ),
                ),
                data: (_) {
                  if (visiblePosts.isEmpty) {
                    return SliverToBoxAdapter(
                      child: _ProfileGridMessage(
                        icon: _showReels
                            ? Icons.play_circle_outline_rounded
                            : Icons.grid_on_rounded,
                        title: _showReels ? 'No Reels yet.' : 'No posts yet.',
                        actionLabel: _showReels
                            ? 'Create a Reel'
                            : 'Share a build',
                        onAction: () => context.go(
                          _showReels
                              ? '${AppRoutes.create}?mode=reel'
                              : AppRoutes.create,
                        ),
                      ),
                    );
                  }

                  return SliverPadding(
                    padding: const EdgeInsets.fromLTRB(3, 3, 3, 28),
                    sliver: SliverLayoutBuilder(
                      builder: (context, constraints) {
                        final count = constraints.crossAxisExtent >= 760
                            ? 4
                            : 3;
                        return SliverGrid.builder(
                          itemCount: visiblePosts.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: count,
                                crossAxisSpacing: 3,
                                mainAxisSpacing: 3,
                                childAspectRatio: 0.92,
                              ),
                          itemBuilder: (context, index) {
                            final post = visiblePosts[index];
                            return _ProfilePostTile(
                              post: post,
                              onTap: () => _openPost(post),
                            );
                          },
                        );
                      },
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

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    final profileId = widget.profile.id;
    ref.invalidate(currentDeveloperProfileProvider);
    ref.invalidate(currentDeveloperProfileStatsProvider);
    ref.invalidate(profilePostsProvider(profileId));
    ref.invalidate(storiesProvider);
    try {
      await Future.wait([
        ref.read(currentDeveloperProfileStatsProvider.future),
        ref.read(profilePostsProvider(profileId).future),
        ref.read(storiesProvider.future),
      ]);
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _signOut() async {
    try {
      await ref.read(authRepositoryProvider)?.signOut();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not sign out. Try again.')),
      );
    }
  }

  Future<void> _openPost(SocialPost post) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.88,
        minChildSize: 0.55,
        maxChildSize: 0.96,
        builder: (context, controller) => Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SocialPostCard(post: post, isOwnPost: true),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileTopBar extends StatelessWidget {
  const _ProfileTopBar({
    required this.username,
    required this.onCreate,
    required this.onSafety,
    required this.onSignOut,
  });

  final String username;
  final VoidCallback onCreate;
  final VoidCallback onSafety;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            '@$username',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: -0.3,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Create',
          onPressed: onCreate,
          icon: const Icon(Icons.add_box_outlined),
        ),
        PopupMenuButton<_ProfileMenuAction>(
          tooltip: 'Profile options',
          onSelected: (action) {
            switch (action) {
              case _ProfileMenuAction.safety:
                onSafety();
                break;
              case _ProfileMenuAction.signOut:
                onSignOut();
                break;
            }
          },
          itemBuilder: (context) => const [
            PopupMenuItem(
              value: _ProfileMenuAction.safety,
              child: Row(
                children: [
                  Icon(Icons.shield_outlined, size: 19),
                  SizedBox(width: 10),
                  Text('Safety center'),
                ],
              ),
            ),
            PopupMenuItem(
              value: _ProfileMenuAction.signOut,
              child: Row(
                children: [
                  Icon(Icons.logout_rounded, size: 19),
                  SizedBox(width: 10),
                  Text('Sign out'),
                ],
              ),
            ),
          ],
          icon: const Icon(Icons.menu_rounded),
        ),
      ],
    );
  }
}

enum _ProfileMenuAction { safety, signOut }

class _ChannelBanner extends StatelessWidget {
  const _ChannelBanner({
    required this.profile,
    required this.stats,
    required this.activeStory,
    required this.onStoryTap,
  });

  final DeveloperProfile profile;
  final AsyncValue<DeveloperProfileStats> stats;
  final SocialStory? activeStory;
  final VoidCallback onStoryTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final name = profile.displayName.trim();
    final initial = name.isEmpty ? 'D' : name.substring(0, 1).toUpperCase();

    return SizedBox(
      height: 124,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 100,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    colors.primary,
                    Color.lerp(colors.primary, colors.tertiary, 0.38)!,
                  ],
                ),
                borderRadius: BorderRadius.circular(17),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: 16,
                    top: 14,
                    child: Icon(
                      Icons.terminal_rounded,
                      size: 31,
                      color: colors.onPrimary.withValues(alpha: 0.22),
                    ),
                  ),
                  Positioned(
                    left: 17,
                    top: 15,
                    child: Text(
                      'DEVELOPER CHANNEL',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onPrimary.withValues(alpha: 0.82),
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 15,
            bottom: 0,
            child: _StoryProfileAvatar(
              initial: initial,
              imageUrl: profile.avatarUrl,
              hasStory: activeStory != null,
              onTap: onStoryTap,
            ),
          ),
          Positioned(
            right: 11,
            top: 25,
            child: stats.when(
              data: (value) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _BannerMetric(
                    value: _formatCount(value.posts),
                    label: 'Posts',
                  ),
                  const SizedBox(width: 15),
                  _BannerMetric(
                    value: _formatCount(value.followers),
                    label: 'Followers',
                  ),
                  const SizedBox(width: 15),
                  _BannerMetric(
                    value: _formatCount(value.following),
                    label: 'Following',
                  ),
                ],
              ),
              loading: () => const SizedBox(
                width: 120,
                height: 30,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              error: (error, stackTrace) => const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerMetric extends StatelessWidget {
  const _BannerMetric({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: colors.onPrimary,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colors.onPrimary.withValues(alpha: 0.78),
            fontWeight: FontWeight.w600,
            fontSize: 10,
          ),
        ),
      ],
    );
  }
}

class _StoryProfileAvatar extends StatelessWidget {
  const _StoryProfileAvatar({
    required this.initial,
    required this.imageUrl,
    required this.hasStory,
    required this.onTap,
  });

  final String initial;
  final String? imageUrl;
  final bool hasStory;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: hasStory ? 'View your story' : 'Add a story',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 88,
          height: 88,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: hasStory
                  ? [colors.primary, colors.tertiary, colors.primary]
                  : [colors.outlineVariant, colors.outlineVariant],
            ),
          ),
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.surface,
            ),
            child: ClipOval(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (imageUrl != null && imageUrl!.isNotEmpty)
                    Image.network(
                      imageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) =>
                          _avatarFallback(colors),
                    )
                  else
                    _avatarFallback(colors),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 25,
                      height: 25,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.surface, width: 2),
                      ),
                      child: Icon(
                        hasStory ? Icons.play_arrow_rounded : Icons.add_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _avatarFallback(ColorScheme colors) {
    return ColoredBox(
      color: colors.primaryContainer,
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            color: colors.onPrimaryContainer,
            fontSize: 27,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}

class _TechStackRow extends StatelessWidget {
  const _TechStackRow({required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: [
        for (final item in items.take(6))
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              item,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.onPrimaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        if (items.length > 6)
          Text(
            '+${items.length - 6}',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }
}

class _ProfileLinkChip extends StatelessWidget {
  const _ProfileLinkChip({
    required this.label,
    required this.icon,
    required this.value,
  });

  final String label;
  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ActionChip(
      avatar: Icon(icon, size: 16, color: colors.primary),
      label: Text(label),
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: value));
        if (!context.mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$label link copied.')));
      },
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: colors.outlineVariant),
    );
  }
}

class _ProfileContentTabs extends StatelessWidget {
  const _ProfileContentTabs({required this.showReels, required this.onChanged});

  final bool showReels;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Divider(height: 1, color: colors.outlineVariant),
        Row(
          children: [
            Expanded(
              child: _ContentTab(
                icon: Icons.grid_on_rounded,
                label: 'Posts',
                selected: !showReels,
                onTap: () => onChanged(false),
              ),
            ),
            Expanded(
              child: _ContentTab(
                icon: Icons.smart_display_outlined,
                label: 'Reels',
                selected: showReels,
                onTap: () => onChanged(true),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ContentTab extends StatelessWidget {
  const _ContentTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 49,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 17,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: selected ? colors.primary : colors.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 11),
            Container(
              height: 2,
              width: 70,
              color: selected ? colors.primary : Colors.transparent,
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfilePostTile extends StatelessWidget {
  const _ProfilePostTile({required this.post, required this.onTap});

  final SocialPost post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final media = post.media.isEmpty ? null : post.media.first;
    final thumbnail = media == null
        ? null
        : media.mediaType == SocialMediaType.video
        ? media.thumbnailUrl
        : media.url;
    final isReel = post.format == SocialPostFormat.reel;
    final engagement = isReel ? post.viewsCount : post.likesCount;

    return Semantics(
      button: true,
      label: '${isReel ? 'Reel' : 'Post'}: ${post.title ?? post.caption}',
      child: Material(
        color: colors.surfaceContainerHighest,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (thumbnail != null && thumbnail.isNotEmpty)
                Image.network(
                  thumbnail,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) =>
                      _tileFallback(context, post),
                )
              else
                _tileFallback(context, post),
              if (isReel)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 21,
                    shadows: [
                      Shadow(
                        color: Colors.black.withValues(alpha: 0.55),
                        blurRadius: 7,
                      ),
                    ],
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 48,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xA8000000)],
                    ),
                  ),
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 6, 7),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isReel
                                ? Icons.play_arrow_rounded
                                : Icons.favorite_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _formatCount(engagement),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tileFallback(BuildContext context, SocialPost post) {
    final colors = Theme.of(context).colorScheme;
    final title = (post.title?.trim().isNotEmpty == true)
        ? post.title!.trim()
        : post.caption.trim();
    return ColoredBox(
      color: colors.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _postTypeIcon(post.postType),
              size: 25,
              color: colors.onPrimaryContainer,
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.onPrimaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _postTypeIcon(String type) => switch (type) {
    'build_log' => Icons.terminal_rounded,
    'technical_discussion' => Icons.forum_outlined,
    'collaboration_request' => Icons.handshake_outlined,
    _ => Icons.rocket_launch_outlined,
  };
}

class _ProfileGridMessage extends StatelessWidget {
  const _ProfileGridMessage({
    required this.icon,
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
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
          Icon(icon, size: 34, color: colors.onSurfaceVariant),
          const SizedBox(height: 11),
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 13),
          FilledButton.tonal(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}

class _ProfileMessage extends StatelessWidget {
  const _ProfileMessage({
    required this.title,
    required this.description,
    required this.onRetry,
  });

  final String title;
  final String description;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.person_search_rounded, size: 38, color: colors.primary),
            const SizedBox(height: 13),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 7),
            Text(
              description,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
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
