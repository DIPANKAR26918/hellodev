import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/messaging/application/messaging_providers.dart';
import '../../core/permissions/app_permission_service.dart';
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

  final StatefulNavigationShell navigationShell;
  final bool showHomeHeader;
  final bool isImmersive;
  final bool canPopCurrentRoute;

  static const _items = <_NavigationItem>[
    _NavigationItem(
      label: 'Home',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
    ),
    _NavigationItem(
      label: 'Build',
      icon: Icons.handyman_outlined,
      selectedIcon: Icons.handyman_rounded,
    ),
    _NavigationItem(
      label: 'Live',
      icon: Icons.sensors_outlined,
      selectedIcon: Icons.sensors_rounded,
    ),
    _NavigationItem(
      label: 'Search',
      icon: Icons.search_outlined,
      selectedIcon: Icons.search_rounded,
    ),
    _NavigationItem(
      label: 'Reels',
      icon: Icons.play_circle_outline_rounded,
      selectedIcon: Icons.play_circle_fill_rounded,
    ),
    _NavigationItem(
      label: 'Inbox',
      icon: Icons.send_outlined,
      selectedIcon: Icons.send_rounded,
    ),
    _NavigationItem(
      label: 'Profile',
      icon: Icons.account_circle_outlined,
      selectedIcon: Icons.account_circle_rounded,
    ),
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
        final useNavigationRail =
            !immersive && constraints.maxWidth >= _wideLayoutBreakpoint;

        return PopScope<Object?>(
          canPop: canPopCurrentRoute,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop && !canPopCurrentRoute) {
              context.go(AppRoutes.feed);
            }
          },
          child: Scaffold(
          appBar: !showHomeHeader || immersive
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
          bottomNavigationBar: immersive || useNavigationRail
              ? null
              : _buildNavigationBar(context),
          ),
        );
      },
    );
  }

  void _selectBranch(BuildContext context, int index) {
    if (index == 0) {
      context.go(AppRoutes.feed);
      return;
    }
    navigationShell.goBranch(index);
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
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) => _selectBranch(context, index),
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
                icon: _items[index].selectedIcon,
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
      selectedIndex: navigationShell.currentIndex,
      onDestinationSelected: (index) => _selectBranch(context, index),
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
            selectedIcon: _NavigationGlyph(icon: item.selectedIcon, selected: true),
            label: Text(item.label),
          ),
      ],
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
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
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
              weight: selected ? 600 : 650,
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
