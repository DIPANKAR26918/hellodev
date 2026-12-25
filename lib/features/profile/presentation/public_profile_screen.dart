import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/layout/app_responsive.dart';
import '../../../app/router/app_routes.dart';
import '../../developers/presentation/developer_portfolio_section.dart';
import '../../social/application/social_providers.dart';
import '../../social/presentation/social_widgets.dart';
import '../application/profile_providers.dart';
import '../domain/developer_profile.dart';

class PublicProfileScreen extends ConsumerStatefulWidget {
  const PublicProfileScreen({required this.profileId, super.key});

  final String profileId;

  @override
  ConsumerState<PublicProfileScreen> createState() =>
      _PublicProfileScreenState();
}

class _PublicProfileScreenState extends ConsumerState<PublicProfileScreen> {
  String? _followStatus;
  bool _followBusy = false;

  @override
  void didUpdateWidget(covariant PublicProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profileId != widget.profileId) {
      _followStatus = null;
      _followBusy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(
      publicDeveloperProfileProvider(widget.profileId),
    );

    return profileAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => _ProfileStatus(
        icon: Icons.cloud_off_rounded,
        title: 'Profile unavailable',
        message: 'Check your connection and try again.',
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(
          publicDeveloperProfileProvider(widget.profileId),
        ),
      ),
      data: (profile) {
        if (profile == null) {
          return const _ProfileStatus(
            icon: Icons.person_off_outlined,
            title: 'This profile is unavailable',
            message: 'The account may have been removed.',
          );
        }
        return _buildProfile(profile);
      },
    );
  }

  Widget _buildProfile(DeveloperProfile profile) {
    final colors = Theme.of(context).colorScheme;
    final currentUserId = ref.watch(socialRepositoryProvider)?.currentUserId;
    final isOwnProfile = currentUserId == profile.id;
    final followStatus = _followStatus ?? profile.followStatus;
    final canViewContent =
        !profile.isPrivate || isOwnProfile || followStatus == 'accepted';

    final stats = canViewContent
        ? ref.watch(publicDeveloperProfileStatsProvider(profile.id))
        : null;
    final posts = canViewContent
        ? ref.watch(profilePostsProvider(profile.id))
        : null;

    return RefreshIndicator(
      color: colors.primary,
      onRefresh: () async {
        ref.invalidate(publicDeveloperProfileProvider(profile.id));
        ref.invalidate(publicDeveloperProfileStatsProvider(profile.id));
        ref.invalidate(profilePostsProvider(profile.id));
        if (canViewContent) {
          await Future.wait([
            ref.read(publicDeveloperProfileProvider(profile.id).future),
            ref.read(publicDeveloperProfileStatsProvider(profile.id).future),
            ref.read(profilePostsProvider(profile.id).future),
          ]);
        } else {
          await ref.read(publicDeveloperProfileProvider(profile.id).future);
        }
      },
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AppResponsive.isDesktopWeb(context) ? 1160 : 820,
          ),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 34),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AuthorAvatar(
                name: profile.displayName,
                imageUrl: profile.avatarUrl,
                radius: 42,
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.45,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '@${profile.username}',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (profile.isVerified) ...[
                      const SizedBox(height: 5),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.verified_rounded, size: 15, color: colors.primary),
                          const SizedBox(width: 4),
                          Text(
                            'Verified developer',
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (profile.isPrivate) ...[
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 14,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Private account',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: colors.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isOwnProfile)
                OutlinedButton(
                  onPressed: () => context.go(AppRoutes.editProfile),
                  child: const Text('Edit'),
                )
              else
                _followButton(profile, followStatus),
            ],
          ),
          const SizedBox(height: 20),
          if (stats != null)
            stats.when(
              loading: () => const SizedBox(
                height: 56,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, stackTrace) => _ProfileStatus(
                icon: Icons.info_outline_rounded,
                title: 'Activity counts unavailable',
                message: 'The profile is visible, but statistics could not load.',
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(
                  publicDeveloperProfileStatsProvider(profile.id),
                ),
              ),
              data: (value) => _ProfileMetrics(stats: value),
            ),
          if (profile.bio.trim().isNotEmpty) ...[
            const SizedBox(height: 18),
            Text(
              profile.bio,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                height: 1.5,
              ),
            ),
          ],
          if (profile.techStack.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final item in profile.techStack)
                  _TechTag(label: item),
              ],
            ),
          ],
          if (profile.githubUrl != null || profile.websiteUrl != null) ...[
            const SizedBox(height: 15),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (profile.githubUrl != null)
                  _ProfileLink(
                    label: 'GitHub',
                    icon: Icons.code_rounded,
                    onTap: () => _openLink(profile.githubUrl!),
                  ),
                if (profile.websiteUrl != null)
                  _ProfileLink(
                    label: 'Website',
                    icon: Icons.link_rounded,
                    onTap: () => _openLink(profile.websiteUrl!),
                  ),
              ],
            ),
          ],
          if (canViewContent) ...[
            const SizedBox(height: 18),
            DeveloperPortfolioSection(
              userId: profile.id,
              isOwner: isOwnProfile,
            ),
          ],
          const SizedBox(height: 20),
          Divider(color: colors.outlineVariant),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Posts & Reels',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.25,
                  ),
                ),
              ),
              if (stats?.asData?.value != null)
                Text(
                  '${_formatCount(stats!.asData!.value.posts)} published',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (!canViewContent)
            _PrivateProfileNotice(
              requested: followStatus == 'pending',
              onFollow: _followBusy ? null : () => _toggleFollow(profile),
            )
          else
            posts!.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, stackTrace) => _ProfileStatus(
                icon: Icons.cloud_off_rounded,
                title: 'Could not load posts',
                message: 'Your profile details are available. Retry the content feed.',
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(profilePostsProvider(profile.id)),
              ),
              data: (items) => items.isEmpty
                  ? const _ProfileStatus(
                      icon: Icons.post_add_rounded,
                      title: 'No posts yet',
                      message: 'Published posts and Reels will appear here.',
                    )
                  : AppResponsive.isDesktopWeb(context)
                      ? Wrap(
                          spacing: 13,
                          runSpacing: 13,
                          children: [
                            for (final post in items)
                              SizedBox(
                                width: 520,
                                child: SocialPostCard(
                                  key: ValueKey('public-profile-post-${post.id}'),
                                  post: post,
                                  isOwnPost: post.authorId == currentUserId,
                                  feedStyle: true,
                                ),
                              ),
                          ],
                        )
                      : Column(
                          children: [
                            for (final post in items)
                              SocialPostCard(
                                key: ValueKey('public-profile-post-${post.id}'),
                                post: post,
                                isOwnPost: post.authorId == currentUserId,
                                feedStyle: true,
                              ),
                          ],
                        ),
            ),
          ],
          ),
        ),
      ),
    );
  }

  Widget _followButton(DeveloperProfile profile, String status) {
    final label = status == 'accepted'
        ? 'Following'
        : status == 'pending'
        ? 'Requested'
        : 'Follow';

    return FilledButton.tonal(
      onPressed: _followBusy ? null : () => _toggleFollow(profile),
      child: _followBusy
          ? const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(label),
    );
  }

  Future<void> _toggleFollow(DeveloperProfile profile) async {
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null || _followBusy) return;

    setState(() => _followBusy = true);
    try {
      final status = await repository.toggleFollow(profile.id);
      if (!mounted) return;
      setState(() => _followStatus = status);
      ref.invalidate(publicDeveloperProfileStatsProvider(profile.id));
      ref.invalidate(profilePostsProvider(profile.id));
      ref.invalidate(homeFeedProvider(false));
      ref.invalidate(homeFeedProvider(true));
      ref.invalidate(storiesProvider);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update follow status.')),
        );
      }
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  Future<void> _openLink(String value) async {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      _showMessage('This profile link is not valid.');
      return;
    }

    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        await Clipboard.setData(ClipboardData(text: uri.toString()));
        _showMessage('Could not open the link. Copied it instead.');
      }
    } catch (_) {
      if (!mounted) return;
      await Clipboard.setData(ClipboardData(text: uri.toString()));
      _showMessage('Could not open the link. Copied it instead.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}

class _ProfileMetrics extends StatelessWidget {
  const _ProfileMetrics({required this.stats});

  final DeveloperProfileStats stats;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _Metric(value: stats.posts, label: 'Posts')),
        Expanded(child: _Metric(value: stats.followers, label: 'Followers')),
        Expanded(child: _Metric(value: stats.following, label: 'Following')),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          _formatCount(value),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _TechTag extends StatelessWidget {
  const _TechTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _ProfileLink extends StatelessWidget {
  const _ProfileLink({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ActionChip(
      avatar: Icon(icon, size: 16, color: colors.primary),
      label: Text(label),
      onPressed: onTap,
    );
  }
}

class _PrivateProfileNotice extends StatelessWidget {
  const _PrivateProfileNotice({
    required this.onFollow,
    required this.requested,
  });

  final VoidCallback? onFollow;
  final bool requested;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 12),
      child: Column(
        children: [
          Icon(Icons.lock_outline_rounded, size: 35, color: colors.primary),
          const SizedBox(height: 12),
          Text(
            'This account is private',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            requested
                ? 'Your follow request is pending.'
                : 'Follow this developer to see their posts and Reels.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 15),
          FilledButton(
            onPressed: onFollow,
            child: Text(requested ? 'Cancel request' : 'Follow'),
          ),
        ],
      ),
    );
  }
}

class _ProfileStatus extends StatelessWidget {
  const _ProfileStatus({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32, color: colors.onSurfaceVariant),
          const SizedBox(height: 11),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: Text(actionLabel!),
            ),
          ],
        ],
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
