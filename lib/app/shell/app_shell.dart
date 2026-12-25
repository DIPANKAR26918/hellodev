import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/permissions/app_permission_service.dart';
import '../../features/messaging/application/messaging_providers.dart';
import '../router/app_routes.dart';

class AppShell extends ConsumerWidget {
  const AppShell({
    required this.navigationShell,
    required this.showHomeHeader,
    this.isImmersive = false,
    this.canPopCurrentRoute = true,
    super.key,
  });

  static const _wideLayoutBreakpoint = 840.0;
  static const _reelsBranchIndex = 4;
  static const _desktopWebBreakpoint = 1160.0;

  @visibleForTesting
  static bool shouldUseDesktopWebLayout({
    required double width,
    bool isWeb = kIsWeb,
  }) => isWeb && width >= _desktopWebBreakpoint;

  final StatefulNavigationShell navigationShell;
  final bool showHomeHeader;
  final bool isImmersive;
  final bool canPopCurrentRoute;

  static const _items = <_NavigationItem>[
    _NavigationItem(label: 'Discover', icon: Symbols.home_rounded),
    _NavigationItem(label: 'Build', icon: Symbols.handyman_rounded),
    _NavigationItem(label: 'Connect', icon: Symbols.group_rounded),
    _NavigationItem(label: 'Workshop', icon: Symbols.sensors_rounded),
    _NavigationItem(label: 'You', icon: Symbols.account_circle_rounded),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Device registration is intentionally watched from the authenticated
    // app shell, not left as an unused provider. This ensures both peers have
    // Signal keys available before either starts a conversation.
    ref.watch(signalDeviceRegistrationProvider);
    unawaited(AppPermissionService.requestInitialLocationPermission());

    return LayoutBuilder(
      builder: (context, constraints) {
        final immersive =
            isImmersive || navigationShell.currentIndex == _reelsBranchIndex;
        final useDesktopWebWorkspace = AppShell.shouldUseDesktopWebLayout(
          width: constraints.maxWidth,
        );
        final useNavigationRail = !immersive &&
            !useDesktopWebWorkspace &&
            constraints.maxWidth >= _wideLayoutBreakpoint;

        return PopScope<Object?>(
          canPop: canPopCurrentRoute,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop && !canPopCurrentRoute) {
              context.go(AppRoutes.feed);
            }
          },
          child: Scaffold(
          appBar: useDesktopWebWorkspace || !showHomeHeader || immersive
              ? null
              : AppBar(
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  toolbarHeight: 64,
                  titleSpacing: useNavigationRail ? 28 : 18,
                  title: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _BrandMark(),
                      const SizedBox(width: 11),
                      Text(
                        'HelloDev',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.8,
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    if (useNavigationRail) ...[
                      IconButton(
                        tooltip: 'Activity',
                        onPressed: () => context.go(AppRoutes.notifications),
                        icon: const Icon(Icons.notifications_none_rounded),
                      ),
                    ] else ...[
                      IconButton(
                        tooltip: 'Activity',
                        onPressed: () => context.go(AppRoutes.notifications),
                        icon: const Icon(Icons.notifications_none_rounded),
                      ),
                      const SizedBox(width: 12),
                    ],
                  ],
                  bottom: PreferredSize(
                    preferredSize: const Size.fromHeight(1),
                    child: Divider(
                      height: 1,
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ),
          body: immersive
              ? navigationShell
              : useDesktopWebWorkspace
              ? _buildDesktopWorkspace(context)
              : SafeArea(
                  top: !showHomeHeader,
                  bottom: false,
                  child: Padding(
                    key: showHomeHeader
                        ? null
                        : const ValueKey('non-home-screen-top-inset'),
                    padding: EdgeInsets.only(top: showHomeHeader ? 0 : 16),
                    child: useNavigationRail
                        ? Row(
                            children: [
                              _buildNavigationRail(
                                context,
                                constraints.maxWidth,
                              ),
                              VerticalDivider(
                                width: 1,
                                thickness: 1,
                                color: Theme.of(context).colorScheme.outlineVariant,
                              ),
                              Expanded(child: navigationShell),
                            ],
                          )
                        : navigationShell,
                  ),
                ),
          bottomNavigationBar:
              immersive || useNavigationRail || useDesktopWebWorkspace
              ? null
              : _buildNavigationBar(context),
          ),
        );
      },
    );
  }

  Widget _buildDesktopWorkspace(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 1360;
    final colors = Theme.of(context).colorScheme;

    return SafeArea(
      child: Row(
        children: [
          _DesktopSidebar(
            compact: compact,
            selectedIndex: _destinationIndexForBranch(
              navigationShell.currentIndex,
            ),
            onSelect: (index) => _selectDestination(context, index),
            onCreate: () => context.go(AppRoutes.create),
          ),
          Expanded(
            child: ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: Column(
                children: [
                  _DesktopToolbar(
                    compact: compact,
                    onSearch: () => context.go(AppRoutes.search),
                    onActivity: () => context.go(AppRoutes.notifications),
                    onProfile: () => context.go(AppRoutes.profile),
                  ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        compact ? 16 : 24,
                        0,
                        compact ? 16 : 24,
                        compact ? 16 : 24,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: colors.outlineVariant.withValues(alpha: 0.8),
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: navigationShell,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  int _destinationIndexForBranch(int branchIndex) => switch (branchIndex) {
    0 || 4 => 0, // Feed and immersive Reels belong to Discovery.
    1 => 1, // Builder Space is the building area.
    3 || 5 => 2, // Developer search and Inbox belong to Connect.
    2 => 3, // Live workshops.
    _ => 4, // Profile is the developer identity.
  };

  void _selectDestination(BuildContext context, int index) {
    final location = switch (index) {
      0 => AppRoutes.feed,
      1 => AppRoutes.explore,
      2 => AppRoutes.search,
      3 => AppRoutes.live,
      _ => AppRoutes.profile,
    };
    context.go(location);
  }

  Widget _buildNavigationBar(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          top: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.78),
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.035),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: NavigationBar(
        height: 64,
        selectedIndex: _destinationIndexForBranch(navigationShell.currentIndex),
        onDestinationSelected: (index) => _selectDestination(context, index),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
        indicatorColor: Colors.transparent,
        destinations: [
          for (var index = 0; index < _items.length; index++)
            NavigationDestination(
              key: ValueKey('navigation-${_items[index].label.toLowerCase()}'),
              icon: _NavigationGlyph(
                icon: _items[index].icon,
                selected: false,
              ),
              selectedIcon: _NavigationGlyph(
                icon: _items[index].icon,
                selected: true,
              ),
              label: _items[index].label,
              tooltip: _items[index].label,
            ),
        ],
      ),
    );
  }

  Widget _buildNavigationRail(
    BuildContext context,
    double availableWidth,
  ) {
    final extended = availableWidth >= 1120;

    return NavigationRail(
      extended: extended,
      labelType: extended ? null : NavigationRailLabelType.all,
      minExtendedWidth: 218,
      groupAlignment: -0.72,
      selectedIndex: _destinationIndexForBranch(navigationShell.currentIndex),
      onDestinationSelected: (index) => _selectDestination(context, index),
      leading: showHomeHeader
          ? Padding(
              padding: const EdgeInsets.only(top: 22, bottom: 18),
              child: extended
                  ? const SizedBox.shrink()
                  : const _BrandMark(size: 38),
            )
          : null,
      destinations: [
        for (final item in _items)
          NavigationRailDestination(
            icon: _NavigationGlyph(icon: item.icon, selected: false),
            selectedIcon: _NavigationGlyph(icon: item.icon, selected: true),
            label: Text(item.label),
          ),
      ],
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.compact,
    required this.selectedIndex,
    required this.onSelect,
    required this.onCreate,
  });

  final bool compact;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return SizedBox(
      width: compact ? 224 : 248,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(
            right: BorderSide(color: colors.outlineVariant),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 24, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const _BrandMark(size: 39),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'HelloDev',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.65,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          'BUILDER NETWORK',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 35),
              Padding(
                padding: const EdgeInsets.only(left: 11, bottom: 10),
                child: Text(
                  'WORKSPACE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                  ),
                ),
              ),
              for (var index = 0; index < AppShell._items.length; index++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: _DesktopNavigationButton(
                    key: ValueKey(
                      'navigation-${AppShell._items[index].label.toLowerCase()}',
                    ),
                    label: index == 4 ? 'Your profile' : AppShell._items[index].label,
                    icon: AppShell._items[index].icon,
                    selected: index == selectedIndex,
                    onTap: () => onSelect(index),
                  ),
                ),
              const Spacer(),
              Divider(color: colors.outlineVariant),
              const SizedBox(height: 13),
              SizedBox(
                height: 48,
                child: FilledButton.tonalIcon(
                  onPressed: onCreate,
                  icon: const Icon(Icons.add_rounded, size: 19),
                  label: const Text('Create'),
                  style: FilledButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 15),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopNavigationButton extends StatelessWidget {
  const _DesktopNavigationButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Tooltip(
      message: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
            decoration: BoxDecoration(
              color: selected
                  ? colors.primaryContainer.withValues(alpha: 0.78)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(13),
              border: selected
                  ? Border.all(color: colors.primary.withValues(alpha: 0.12))
                  : null,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: selected ? colors.primary : colors.onSurface,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
                if (selected)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopToolbar extends StatelessWidget {
  const _DesktopToolbar({
    required this.compact,
    required this.onSearch,
    required this.onActivity,
    required this.onProfile,
  });

  final bool compact;
  final VoidCallback onSearch;
  final VoidCallback onActivity;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      height: 78,
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 28),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.8)),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'HELLODEV WORKSPACE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Build. Explore. Collaborate.',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.25,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: compact ? 292 : 360,
            height: 44,
            child: Material(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(13),
              child: InkWell(
                onTap: onSearch,
                borderRadius: BorderRadius.circular(13),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Find developers to build with',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.arrow_outward_rounded,
                        size: 16,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          IconButton(
            tooltip: 'Activity',
            onPressed: onActivity,
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const SizedBox(width: 3),
          IconButton(
            tooltip: 'Your profile',
            onPressed: onProfile,
            icon: const Icon(Icons.account_circle_outlined),
          ),
        ],
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({this.size = 38});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/icons/hellodev-mark.webp',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}

class _NavigationItem {
  const _NavigationItem({
    required this.label,
    required this.icon,
  });

  final String label;
  final IconData icon;
}

class _NavigationGlyph extends StatelessWidget {
  const _NavigationGlyph({
    required this.icon,
    required this.selected,
  });

  final IconData icon;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return SizedBox(
      height: 34,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedScale(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            scale: selected ? 1.06 : 1,
            child: Icon(
              icon,
              size: selected ? 25 : 26,
              fill: 0,
              weight: selected ? 350 : 300,
              grade: -25,
              opticalSize: 24,
              color: selected ? colors.primary : colors.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            width: selected ? 4 : 0,
            height: 4,
            decoration: BoxDecoration(
              color: selected ? colors.primary : Colors.transparent,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }
}
