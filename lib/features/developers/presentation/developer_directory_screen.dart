import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/layout/app_responsive.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/permissions/app_permission_service.dart';
import '../../social/presentation/social_widgets.dart';
import '../application/developer_tools_providers.dart';
import '../domain/developer_tools_models.dart';

class DeveloperDirectoryScreen extends ConsumerStatefulWidget {
  const DeveloperDirectoryScreen({
    this.projectId,
    this.showAppBar = true,
    super.key,
  });

  final String? projectId;
  final bool showAppBar;

  @override
  ConsumerState<DeveloperDirectoryScreen> createState() =>
      _DeveloperDirectoryScreenState();
}

class _DeveloperDirectoryScreenState
    extends ConsumerState<DeveloperDirectoryScreen> {
  static const _skillOptions = [
    'Flutter',
    'Dart',
    'React',
    'TypeScript',
    'JavaScript',
    'Node.js',
    'Python',
    'Java',
    'Kotlin',
    'Swift',
    'Rust',
    'Go',
    'Supabase',
    'Firebase',
    'PostgreSQL',
    'Machine Learning',
  ];
  static const _roleOptions = [
    'Frontend',
    'Backend',
    'Full-stack',
    'Mobile',
    'UI/UX',
    'DevOps',
    'AI/ML',
    'QA',
    'Product',
  ];

  final _search = TextEditingController();
  static const _nearbyOptInKey = 'hellodev.nearby.discovery.enabled.v1';
  final _secureStorage = const FlutterSecureStorage();
  final Set<String> _skills = {};
  final Set<String> _roles = {};
  bool _verifiedOnly = false;
  String _availability = 'any';
  bool _nearbyEnabled = false;
  bool _nearbyBusy = false;
  bool _nearbyStateLoaded = false;
  String? _nearbyMessage;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreNearbyDiscovery());
  }

  Future<void> _restoreNearbyDiscovery() async {
    try {
      final enabled = await _secureStorage.read(key: _nearbyOptInKey) == 'true';
      if (!mounted) return;
      setState(() {
        _nearbyEnabled = enabled;
        _nearbyStateLoaded = true;
      });
      if (enabled) {
        await _refreshNearbyLocation(showSettingsHelp: false);
      }
    } catch (_) {
      if (mounted) setState(() => _nearbyStateLoaded = true);
    }
  }

  Future<bool> _canUseLocation({required bool showSettingsHelp}) async {
    final allowed = await AppPermissionService.hasLocationPermission();
    if (!allowed) {
      if (showSettingsHelp && mounted) {
        await AppPermissionService.showLocationSettingsHelp(context);
      }
      return false;
    }

    final serviceEnabled =
        await AppPermissionService.locationServicesEnabled();
    if (!serviceEnabled) {
      if (showSettingsHelp && mounted) {
        await AppPermissionService.showLocationSettingsHelp(
          context,
          servicesDisabled: true,
        );
      }
      return false;
    }
    return true;
  }

  Future<void> _enableNearbyDiscovery() async {
    if (_nearbyBusy) return;
    final consent = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Enable nearby discovery?'),
        content: const Text(
          'HelloDev will use your location to find developers near you. '
          'Your exact coordinates stay private and are never shown to other '
          'users; they only see an approximate distance. Nearby visibility '
          'expires automatically after 24 hours, and you can turn it off any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Enable nearby'),
          ),
        ],
      ),
    );
    if (consent != true || !mounted) return;
    await _refreshNearbyLocation(showSettingsHelp: true);
  }

  Future<void> _refreshNearbyLocation({
    required bool showSettingsHelp,
  }) async {
    if (_nearbyBusy || !mounted) return;
    if (!await _canUseLocation(showSettingsHelp: showSettingsHelp)) {
      if (mounted) {
        setState(() {
          _nearbyMessage =
              'Enable Location for HelloDev in phone settings, then refresh.';
        });
      }
      return;
    }

    setState(() {
      _nearbyBusy = true;
      _nearbyMessage = null;
    });
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 15),
        ),
      );
      final repository = ref.read(developerToolsRepositoryProvider);
      if (repository == null) {
        throw StateError('Sign in to use nearby discovery.');
      }
      await repository.setNearbyDiscoveryLocation(
        latitude: position.latitude,
        longitude: position.longitude,
        discoverable: true,
      );
      await _secureStorage.write(key: _nearbyOptInKey, value: 'true');
      if (!mounted) return;
      setState(() {
        _nearbyEnabled = true;
        _nearbyMessage = null;
      });
      ref.invalidate(nearbyDeveloperSearchProvider);
    } catch (_) {
      if (mounted) {
        setState(() {
          _nearbyMessage =
              'Could not update your nearby list. Check Location settings and try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _nearbyBusy = false);
    }
  }

  Future<void> _disableNearbyDiscovery() async {
    if (_nearbyBusy) return;
    setState(() => _nearbyBusy = true);
    try {
      final repository = ref.read(developerToolsRepositoryProvider);
      await repository?.setNearbyDiscoveryLocation(
        latitude: 0,
        longitude: 0,
        discoverable: false,
      );
      await _secureStorage.write(key: _nearbyOptInKey, value: 'false');
      ref.invalidate(nearbyDeveloperSearchProvider);
      if (mounted) {
        setState(() {
          _nearbyEnabled = false;
          _nearbyMessage = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _nearbyMessage = 'Could not turn off nearby discovery. Try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _nearbyBusy = false);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isMatching = widget.projectId != null;
    final filters = DeveloperSearchFilters(
      query: _search.text,
      skills: _skills.toList()..sort(),
      roles: _roles.toList()..sort(),
      verifiedOnly: _verifiedOnly,
      availability: _availability,
    );
    final results = isMatching
        ? ref.watch(developerProjectMatchesProvider(widget.projectId!))
        : ref.watch(developerDirectorySearchProvider(filters));
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              title: Text(isMatching ? 'Project collaborators' : 'Find developers'),
              actions: [
                if (!isMatching)
                  IconButton(
                    tooltip: 'Browse topics',
                    onPressed: () => context.go(AppRoutes.topicDiscoveryPath),
                    icon: const Icon(Icons.tag_rounded),
                  ),
              ],
            )
          : null,
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: AppResponsive.isDesktopWeb(context) ? 1240 : 860),
          child: CustomScrollView(
            slivers: [
              if (!isMatching)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(17, 14, 17, 12),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Find the right people to build with.',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'Search by name, bio, language, framework, role and availability.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: 'Name, username, developer ID or skills',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _search.text.isEmpty
                                ? null
                                : IconButton(
                                    onPressed: () {
                                      _search.clear();
                                      setState(() {});
                                    },
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 15),
                        _NearbyDiscoveryPanel(
                          enabled: _nearbyEnabled,
                          loading: _nearbyBusy || !_nearbyStateLoaded,
                          message: _nearbyMessage,
                          onEnable: _enableNearbyDiscovery,
                          onRefresh: () => _refreshNearbyLocation(
                            showSettingsHelp: true,
                          ),
                          onDisable: _disableNearbyDiscovery,
                        ),
                        const SizedBox(height: 15),
                        Text(
                          'Technologies',
                          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: [
                            for (final skill in _skillOptions)
                              FilterChip(
                                label: Text(skill),
                                selected: _skills.contains(skill),
                                onSelected: (selected) => setState(() {
                                  selected ? _skills.add(skill) : _skills.remove(skill);
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Roles',
                          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: [
                            for (final role in _roleOptions)
                              FilterChip(
                                label: Text(role),
                                selected: _roles.contains(role),
                                onSelected: (selected) => setState(() {
                                  selected ? _roles.add(role) : _roles.remove(role);
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 9,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            FilterChip(
                              avatar: const Icon(Icons.verified_rounded, size: 17),
                              label: const Text('Verified only'),
                              selected: _verifiedOnly,
                              onSelected: (value) => setState(() => _verifiedOnly = value),
                            ),
                            SizedBox(
                              width: 180,
                              child: DropdownButtonFormField<String>(
                                initialValue: _availability,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Availability',
                                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'any', child: Text('Any availability')),
                                  DropdownMenuItem(value: 'open', child: Text('Open to work')),
                                  DropdownMenuItem(value: 'selective', child: Text('Selective')),
                                  DropdownMenuItem(value: 'unavailable', child: Text('Unavailable')),
                                ],
                                onChanged: (value) => setState(() => _availability = value ?? 'any'),
                              ),
                            ),
                          ],
                        ),
                        if (_skills.isNotEmpty || _roles.isNotEmpty || _verifiedOnly || _availability != 'any')
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () => setState(() {
                                _skills.clear();
                                _roles.clear();
                                _verifiedOnly = false;
                                _availability = 'any';
                              }),
                              child: const Text('Clear filters'),
                            ),
                          ),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      'People are ranked using overlap between their listed skills and roles your project is seeking. Private profiles and blocked accounts are excluded.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
              results.when(
                loading: () => const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, stackTrace) => SliverFillRemaining(
                  hasScrollBody: false,
                  child: _DirectoryState(
                    icon: Icons.cloud_off_rounded,
                    title: 'Developer search is unavailable',
                    message: 'Check your connection and try again.',
                    action: () {
                      if (isMatching) {
                        ref.invalidate(developerProjectMatchesProvider(widget.projectId!));
                      } else {
                        ref.invalidate(developerDirectorySearchProvider(filters));
                      }
                    },
                  ),
                ),
                data: (developers) {
                  if (developers.isEmpty) {
                    return SliverFillRemaining(
                      hasScrollBody: false,
                      child: _DirectoryState(
                        icon: Icons.person_search_rounded,
                        title: isMatching ? 'No close matches yet' : 'No developers found',
                        message: isMatching
                            ? 'Try broadening the project roles or skills. Developers can also discover the project and request to join.'
                            : 'Try another search or remove one of the filters.',
                      ),
                    );
                  }
                  return SliverPadding(
                    padding: const EdgeInsets.fromLTRB(15, 2, 15, 28),
                    sliver: AppResponsive.isDesktopWeb(context)
                        ? SliverGrid(
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  mainAxisExtent: 184,
                                  crossAxisSpacing: 14,
                                  mainAxisSpacing: 12,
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
                                    horizontal: 13,
                                    vertical: 5,
                                  ),
                                  child: _DeveloperTile(
                                    developer: developers[index],
                                    showMatchScore: isMatching,
                                  ),
                                ),
                              ),
                              childCount: developers.length,
                            ),
                          )
                        : SliverList.separated(
                            itemCount: developers.length,
                            separatorBuilder: (_, _) => Divider(
                              height: 1,
                              color: colors.outlineVariant,
                            ),
                            itemBuilder: (context, index) => _DeveloperTile(
                              developer: developers[index],
                              showMatchScore: isMatching,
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
}

class _NearbyDiscoveryPanel extends ConsumerWidget {
  const _NearbyDiscoveryPanel({
    required this.enabled,
    required this.loading,
    required this.message,
    required this.onEnable,
    required this.onRefresh,
    required this.onDisable,
  });

  final bool enabled;
  final bool loading;
  final String? message;
  final VoidCallback onEnable;
  final VoidCallback onRefresh;
  final VoidCallback onDisable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final nearby = enabled ? ref.watch(nearbyDeveloperSearchProvider) : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.near_me_outlined, color: colors.primary, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Developers near you',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (enabled) ...[
                IconButton(
                  tooltip: 'Refresh nearby developers',
                  visualDensity: VisualDensity.compact,
                  onPressed: loading ? null : onRefresh,
                  icon: const Icon(Icons.refresh_rounded, size: 19),
                ),
                IconButton(
                  tooltip: 'Turn off nearby visibility',
                  visualDensity: VisualDensity.compact,
                  onPressed: loading ? null : onDisable,
                  icon: const Icon(Icons.visibility_off_outlined, size: 19),
                ),
              ],
            ],
          ),
          const SizedBox(height: 3),
          Text(
            'Find builders around your area. Only an approximate distance is shown; your exact location stays private.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          if (!enabled) ...[
            const SizedBox(height: 11),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: loading ? null : onEnable,
                icon: const Icon(Icons.my_location_rounded, size: 17),
                label: const Text('Enable nearby discovery'),
              ),
            ),
          ] else ...[
            if (loading) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(minHeight: 2),
            ] else if (nearby != null) ...[
              const SizedBox(height: 8),
              nearby.when(
                loading: () => const LinearProgressIndicator(minHeight: 2),
                error: (error, stackTrace) => Text(
                  'Nearby developers could not be loaded. Refresh to try again.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                data: (developers) {
                  if (developers.isEmpty) {
                    return Text(
                      'No nearby developers are sharing their availability yet.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (final developer in developers)
                        _NearbyDeveloperTile(developer: developer),
                    ],
                  );
                },
              ),
            ],
            if (message != null) ...[
              const SizedBox(height: 7),
              Text(
                message!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.error,
                  height: 1.35,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _NearbyDeveloperTile extends StatelessWidget {
  const _NearbyDeveloperTile({required this.developer});

  final DeveloperDirectoryEntry developer;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => context.push(AppRoutes.publicProfilePath(developer.id)),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            AuthorAvatar(
              name: developer.displayName,
              imageUrl: developer.avatarUrl,
              radius: 19,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    developer.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '@${developer.username}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (developer.distanceKm != null)
              Text(
                developer.distanceKm == 0
                    ? 'Nearby'
                    : '≈ ${developer.distanceKm} km',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: colors.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _DeveloperTile extends StatelessWidget {
  const _DeveloperTile({
    required this.developer,
    required this.showMatchScore,
  });

  final DeveloperDirectoryEntry developer;
  final bool showMatchScore;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => context.push(AppRoutes.publicProfilePath(developer.id)),
            customBorder: const CircleBorder(),
            child: AuthorAvatar(
              name: developer.displayName,
              imageUrl: developer.avatarUrl,
              radius: 26,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      developer.displayName,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (developer.isVerified)
                      Tooltip(
                        message: 'Verified developer',
                        child: Icon(Icons.verified_rounded, size: 16, color: colors.primary),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '@${developer.username} · ${_availabilityLabel(developer.availabilityStatus)}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                if (developer.bio.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    developer.bio,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 7),
                if (showMatchScore)
                  Text(
                    '${developer.matchScore} match points',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                if (developer.matchedSkills.isNotEmpty || developer.matchedRoles.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: [
                        for (final skill in developer.matchedSkills)
                          _MatchTag(label: skill),
                        for (final role in developer.matchedRoles)
                          _MatchTag(label: role),
                      ],
                    ),
                  )
                else if (developer.techStack.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: [
                        for (final skill in developer.techStack.take(5))
                          _MatchTag(label: skill),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 7),
          IconButton(
            tooltip: 'View developer profile',
            onPressed: () => context.push(AppRoutes.publicProfilePath(developer.id)),
            icon: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
          ),
        ],
      ),
    );
  }

  String _availabilityLabel(String value) => switch (value) {
    'open' => 'Open to work',
    'selective' => 'Selective',
    _ => 'Unavailable',
  };
}

class _MatchTag extends StatelessWidget {
  const _MatchTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _DirectoryState extends StatelessWidget {
  const _DirectoryState({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 36, color: colors.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: 10),
            TextButton(onPressed: action, child: const Text('Retry')),
          ],
        ],
      ),
    );
  }
}
