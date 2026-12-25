import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../../app/layout/app_adaptive_modal.dart';
import '../../../app/layout/app_responsive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/providers/supabase_client_provider.dart';
import '../../../shared/widgets/feature_empty_state.dart';
import '../../auth/application/auth_providers.dart';
import '../../build/application/build_providers.dart';
import '../../build/presentation/build_hub_screen.dart';
import '../../developers/presentation/developer_portfolio_section.dart';
import '../../ranking/presentation/developer_rank_section.dart';
import '../../social/application/social_providers.dart';
import '../../social/domain/social_models.dart';
import '../../social/presentation/social_widgets.dart';
import '../application/profile_providers.dart';
import '../domain/developer_profile.dart';
import 'profile_avatar_crop_screen.dart';
import 'profile_photo_viewer.dart';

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
  bool _isAvatarBusy = false;
  final ImagePicker _imagePicker = ImagePicker();

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final theme = Theme.of(context);
    final stats = ref.watch(currentDeveloperProfileStatsProvider);
    final posts = ref.watch(profilePostsProvider(profile.id));
    final stories = ref.watch(storiesProvider);
    final ownStories = stories.maybeWhen(
      data: (items) => items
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
          constraints: BoxConstraints(maxWidth: AppResponsive.isDesktopWeb(context) ? 1240 : 860),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: _ProfileTopBar(
                    onSafety: () => context.push(AppRoutes.safetyCenter),
                    onSignOut: _signOut,
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: _ProfileOverview(
                    profile: profile,
                    username: profile.username,
                    stats: stats,
                    activeStory: activeStory,
                    isAvatarBusy: _isAvatarBusy,
                    onAvatarTap: _showAvatarPreview,
                    onAvatarLongPress: _showAvatarOptions,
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
                  child: _ProfileDetailsSection(
                    profile: profile,
                    onEdit: () => context.go(AppRoutes.editProfile),
                  ),
                ),
              ),
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(20, 18, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: _ProfileFootprintSection(),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: _ProfileBuildActions(
                    onCreateProject: () => showCreateProjectSheet(context, ref),
                    onExploreProjects: () => context.go(AppRoutes.explore),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(2, 0, 2, 0),
                sliver: SliverToBoxAdapter(
                  child: DeveloperPortfolioSection(
                    userId: profile.id,
                    isOwner: true,
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    'Activity',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.35,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.only(top: 7),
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
                        actionLabel:
                            _showReels ? 'Create a Reel' : 'Share a build',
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
                        final count = constraints.crossAxisExtent >= 1120
                            ? 5
                            : constraints.crossAxisExtent >= 720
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

  Future<void> _showAvatarPreview() async {
    final avatarUrl = widget.profile.avatarUrl;
    if (avatarUrl == null || avatarUrl.trim().isEmpty) {
      await _showAvatarOptions();
      return;
    }
    await showProfilePhotoPreview(
      context,
      imageUrl: avatarUrl,
      displayName: widget.profile.displayName,
    );
  }

  Future<void> _showAvatarOptions() async {
    if (_isAvatarBusy) return;

    final action = await AppAdaptiveModal.show<_AvatarAction>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).colorScheme;
        final avatarUrl = widget.profile.avatarUrl;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Profile photo',
                style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                avatarUrl == null || avatarUrl.isEmpty
                    ? 'Add a photo so people can recognise you.'
                    : 'Update or remove your current photo.',
                textAlign: TextAlign.center,
                style: Theme.of(sheetContext).textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              Container(
                width: 104,
                height: 104,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colors.surfaceContainerHighest,
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: ClipOval(
                  child: avatarUrl != null && avatarUrl.isNotEmpty
                      ? Image.network(
                          avatarUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              _avatarPlaceholder(colors, size: 48),
                        )
                      : _avatarPlaceholder(colors, size: 48),
                ),
              ),
              const SizedBox(height: 18),
              _AvatarOptionTile(
                icon: Icons.photo_library_outlined,
                title: 'Choose from gallery',
                onTap: () => Navigator.pop(
                  sheetContext,
                  _AvatarAction.gallery,
                ),
              ),
              if (!kIsWeb)
                _AvatarOptionTile(
                  icon: Icons.camera_alt_outlined,
                  title: 'Take a photo',
                  onTap: () => Navigator.pop(
                    sheetContext,
                    _AvatarAction.camera,
                  ),
                ),
              if (avatarUrl != null && avatarUrl.isNotEmpty)
                _AvatarOptionTile(
                  icon: Icons.delete_outline_rounded,
                  title: 'Remove current photo',
                  isDestructive: true,
                  onTap: () => Navigator.pop(
                    sheetContext,
                    _AvatarAction.remove,
                  ),
                ),
            ],
          ),
        );
      },
    );

    if (!mounted || action == null) return;
    switch (action) {
      case _AvatarAction.gallery:
        await _pickAndUploadAvatar(ImageSource.gallery);
        break;
      case _AvatarAction.camera:
        await _pickAndUploadAvatar(ImageSource.camera);
        break;
      case _AvatarAction.remove:
        await _removeAvatar();
        break;
    }
  }

  Future<void> _pickAndUploadAvatar(ImageSource source) async {
    if (_isAvatarBusy) return;
    setState(() => _isAvatarBusy = true);
    try {
      final selectedImage = await _imagePicker.pickImage(
        source: source,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 95,
      );
      if (selectedImage == null) return;

      final sourceBytes = await selectedImage.readAsBytes();
      if (sourceBytes.isEmpty) {
        _showAvatarFeedback('That image could not be read. Choose another one.');
        return;
      }
      if (!mounted) return;

      final croppedBytes = await Navigator.of(context).push<Uint8List>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => ProfileAvatarCropScreen(imageBytes: sourceBytes),
        ),
      );
      if (croppedBytes == null || !mounted) return;
      if (croppedBytes.length > 5 * 1024 * 1024) {
        _showAvatarFeedback('The cropped photo is too large. Please try another.');
        return;
      }

      final repository = ref.read(profileRepositoryProvider);
      if (repository == null) {
        _showAvatarFeedback('Profile storage is not available right now.');
        return;
      }

      await repository.uploadAvatar(
        croppedBytes,
        extension: 'png',
        contentType: 'image/png',
      );
      ref.invalidate(currentDeveloperProfileProvider);
      ref.invalidate(homeLandingProvider);
      ref.invalidate(profilePostsProvider(widget.profile.id));
      _showAvatarFeedback('Profile photo updated.');
    } catch (_) {
      _showAvatarFeedback(
        source == ImageSource.camera
            ? 'Could not use the camera. Check its permission and try again.'
            : 'Could not update your photo. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _isAvatarBusy = false);
    }
  }

  Future<void> _removeAvatar() async {
    if (_isAvatarBusy) return;
    setState(() => _isAvatarBusy = true);
    try {
      final repository = ref.read(profileRepositoryProvider);
      if (repository == null) {
        _showAvatarFeedback('Profile storage is not available right now.');
        return;
      }
      await repository.removeAvatar();
      ref.invalidate(currentDeveloperProfileProvider);
      ref.invalidate(homeLandingProvider);
      ref.invalidate(profilePostsProvider(widget.profile.id));
      _showAvatarFeedback('Profile photo removed.');
    } catch (_) {
      _showAvatarFeedback('Could not remove your photo. Please try again.');
    } finally {
      if (mounted) setState(() => _isAvatarBusy = false);
    }
  }

  void _showAvatarFeedback(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _avatarPlaceholder(ColorScheme colors, {double size = 46}) {
    return ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.person_rounded,
          size: size,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    final profileId = widget.profile.id;
    ref.invalidate(currentDeveloperProfileProvider);
    ref.invalidate(homeLandingProvider);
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
    if (post.format == SocialPostFormat.reel) {
      await context.push(
        Uri(
          path: AppRoutes.reels,
          queryParameters: {'postId': post.id},
        ).toString(),
        extra: post,
      );
      return;
    }

    await AppAdaptiveModal.show<void>(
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

class _ProfileBuildActions extends StatelessWidget {
  const _ProfileBuildActions({
    required this.onCreateProject,
    required this.onExploreProjects,
  });

  final VoidCallback onCreateProject;
  final VoidCallback onExploreProjects;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(13, 9, 8, 9),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.72),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.rocket_launch_outlined,
            color: colors.primary,
            size: 21,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              'Start a world',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.1,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Explore worlds',
            onPressed: onExploreProjects,
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.arrow_forward_rounded,
              color: colors.onSurfaceVariant,
              size: 19,
            ),
          ),
          const SizedBox(width: 2),
          FilledButton.tonal(
            onPressed: onCreateProject,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 13),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Start'),
          ),
        ],
      ),
    );
  }
}

class _ProfileTopBar extends StatelessWidget {
  const _ProfileTopBar({
    required this.onSafety,
    required this.onSignOut,
  });

  final VoidCallback onSafety;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      children: [
        Expanded(
          child: Text(
            'Profile',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: -0.45,
            ),
          ),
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
          icon: Icon(
            Icons.more_horiz_rounded,
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

enum _ProfileMenuAction { safety, signOut }

class _ProfileOverview extends StatelessWidget {
  const _ProfileOverview({
    required this.profile,
    required this.username,
    required this.stats,
    required this.activeStory,
    required this.isAvatarBusy,
    required this.onAvatarTap,
    required this.onAvatarLongPress,
    required this.onStoryTap,
  });

  final DeveloperProfile profile;
  final String username;
  final AsyncValue<DeveloperProfileStats> stats;
  final SocialStory? activeStory;
  final bool isAvatarBusy;
  final VoidCallback onAvatarTap;
  final VoidCallback onAvatarLongPress;
  final VoidCallback onStoryTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _StoryProfileAvatar(
              imageUrl: profile.avatarUrl,
              hasStory: activeStory != null,
              isBusy: isAvatarBusy,
              onTap: onAvatarTap,
              onLongPress: onAvatarLongPress,
              onStoryTap: onStoryTap,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 3,
                    children: [
                      Text(
                        profile.displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.45,
                          height: 1.12,
                        ),
                      ),
                      if (profile.isVerified)
                        Icon(
                          Icons.verified_rounded,
                          size: 18,
                          color: colors.primary,
                        ),
                      if (profile.isPrivate)
                        Icon(
                          Icons.lock_outline_rounded,
                          size: 16,
                          color: colors.onSurfaceVariant,
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '@$username',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        stats.when(
          data: (value) => _statsRow(context, value),
          loading: () => _statsRow(context, null),
          error: (error, stackTrace) => _statsRow(context, null),
        ),
      ],
    );
  }

  Widget _statsRow(BuildContext context, DeveloperProfileStats? value) {
    final colors = Theme.of(context).colorScheme;
    return Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: colors.outlineVariant.withValues(alpha: 0.8),
              ),
              bottom: BorderSide(
                color: colors.outlineVariant.withValues(alpha: 0.8),
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: _ProfileStat(
                  value: value == null ? '—' : _formatCount(value.posts),
                  label: 'Posts',
                ),
              ),
              Container(
                width: 1,
                height: 28,
                color: colors.outlineVariant,
              ),
              Expanded(
                child: _ProfileStat(
                  value: value == null ? '—' : _formatCount(value.followers),
                  label: 'Followers',
                ),
              ),
              Container(
                width: 1,
                height: 28,
                color: colors.outlineVariant,
              ),
              Expanded(
                child: _ProfileStat(
                  value: value == null ? '—' : _formatCount(value.following),
                  label: 'Following',
                ),
              ),
            ],
          ),
    );
  }
}

class _ProfileDetailsSection extends StatelessWidget {
  const _ProfileDetailsSection({
    required this.profile,
    required this.onEdit,
  });

  final DeveloperProfile profile;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasBio = profile.bio.trim().isNotEmpty;
    final hasStack = profile.techStack.isNotEmpty;
    final hasLinks =
        (profile.githubUrl?.trim().isNotEmpty ?? false) ||
        (profile.websiteUrl?.trim().isNotEmpty ?? false);
    final hasRoles = profile.collaborationRoles.isNotEmpty;
    final availability = switch (profile.availabilityStatus) {
      'selective' => 'Selective collaboration',
      'unavailable' => 'Unavailable',
      _ => 'Open to collaboration',
    };
    final isAvailable = profile.availabilityStatus != 'unavailable';
    final statusColor = isAvailable
        ? colors.primary
        : colors.onSurfaceVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasBio)
          Text(
            profile.bio.trim(),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurface,
              height: 1.5,
              fontSize: 14.5,
            ),
          ),
        if (hasBio) const SizedBox(height: 12),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: 0.65),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  availability,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (hasRoles) ...[
          const SizedBox(height: 13),
          Text(
            'Roles',
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          _TechStackRow(items: profile.collaborationRoles),
        ],
        if (hasStack) ...[
          const SizedBox(height: 13),
          Text(
            'Tech stack',
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          _TechStackRow(items: profile.techStack),
        ],
        if (hasLinks) ...[
          const SizedBox(height: 13),
          Wrap(
            spacing: 8,
            runSpacing: 7,
            children: [
              if (profile.githubUrl?.trim().isNotEmpty ?? false)
                _ProfileLinkChip(
                  label: 'GitHub',
                  icon: Icons.code_rounded,
                  value: profile.githubUrl!,
                ),
              if (profile.websiteUrl?.trim().isNotEmpty ?? false)
                _ProfileLinkChip(
                  label: 'Website',
                  icon: Icons.language_rounded,
                  value: profile.websiteUrl!,
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 17),
                label: const Text('Edit profile'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 43),
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () =>
                    context.push(AppRoutes.platformConnectionsPath),
                icon: const Icon(Icons.link_rounded, size: 17),
                label: const Text('Accounts'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 43),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({required this.value, required this.label});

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
          maxLines: 1,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.45,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _StoryProfileAvatar extends StatelessWidget {
  const _StoryProfileAvatar({
    required this.imageUrl,
    required this.hasStory,
    required this.isBusy,
    required this.onTap,
    required this.onLongPress,
    required this.onStoryTap,
  });

  final String? imageUrl;
  final bool hasStory;
  final bool isBusy;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onStoryTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'Change profile photo',
      child: SizedBox(
        width: 92,
        height: 92,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: InkWell(
                onTap: isBusy ? null : onTap,
                onLongPress: isBusy ? null : onLongPress,
                customBorder: const CircleBorder(),
                child: Container(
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
                                  _avatarPlaceholder(colors),
                            )
                          else
                            _avatarPlaceholder(colors),
                          if (isBusy)
                            ColoredBox(
                              color: Colors.black.withValues(alpha: 0.32),
                              child: const Center(
                                child: SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: Material(
                color: colors.primary,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: onStoryTap,
                  customBorder: const CircleBorder(),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      hasStory ? Icons.play_arrow_rounded : Icons.add_rounded,
                      color: colors.onPrimary,
                      size: 17,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avatarPlaceholder(ColorScheme colors) {
    return ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.person_rounded,
          size: 47,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
  }
}

enum _AvatarAction { gallery, camera, remove }

class _AvatarOptionTile extends StatelessWidget {
  const _AvatarOptionTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.isDestructive = false,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = isDestructive ? colors.error : colors.onSurface;
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: Icon(icon, color: foreground),
      title: Text(
        title,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w700,
        ),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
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
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Text(
              item,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        if (items.length > 6)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              '+${items.length - 6}',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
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

class _ProfileFootprintSection extends StatelessWidget {
  const _ProfileFootprintSection();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 7),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.68),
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
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.fingerprint_rounded,
                  color: colors.onPrimaryContainer,
                  size: 21,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Developer footprint',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'A record built from real work.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const _ProfileContributionSummary(),
          const SizedBox(height: 5),
          Divider(height: 1, color: colors.outlineVariant),
          Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              initiallyExpanded: false,
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              leading: Icon(
                Icons.timeline_rounded,
                size: 20,
                color: colors.onSurfaceVariant,
              ),
              title: Text(
                'Detailed contribution record',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              subtitle: Text(
                'Coding accounts and full activity history',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              children: const [
                Padding(
                  padding: EdgeInsets.fromLTRB(0, 0, 0, 14),
                  child: DeveloperRankSection(
                    showHeading: false,
                    compact: true,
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

class _ProfileContributionSummary extends ConsumerWidget {
  const _ProfileContributionSummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reputation = ref.watch(builderReputationProvider);
    final colors = Theme.of(context).colorScheme;

    return reputation.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 5),
        child: LinearProgressIndicator(minHeight: 2),
      ),
      error: (error, stackTrace) => Text(
        'Contribution details are unavailable right now.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      data: (value) => Row(
        children: [
          Expanded(
            child: _ProofMetric(
              value: value.acceptedSolutions,
              label: 'Accepted',
            ),
          ),
          Expanded(
            child: _ProofMetric(
              value: value.projectsJoined,
              label: 'Projects',
            ),
          ),
          Expanded(
            child: _ProofMetric(
              value: value.missionsSubmitted,
              label: 'Missions',
            ),
          ),
        ],
      ),
    );
  }
}

class _ProofMetric extends StatelessWidget {
  const _ProofMetric({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value.toString(),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
              ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}
