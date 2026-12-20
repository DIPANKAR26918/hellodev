import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../router/app_routes.dart';

class AppShell extends StatelessWidget {
  const AppShell({
    required this.navigationShell,
    this.isImmersive = false,
    this.canPopCurrentRoute = true,
    super.key,
  });

  static const _wideLayoutBreakpoint = 840.0;
  static const _reelsBranchIndex = 3;

  final StatefulNavigationShell navigationShell;
  final bool isImmersive;
  final bool canPopCurrentRoute;

  static const _items = <_NavigationItem>[
    _NavigationItem(
      label: 'Home',
      icon: CupertinoIcons.house,
      selectedIcon: CupertinoIcons.house_fill,
    ),
    _NavigationItem(
      label: 'Build',
      icon: Icons.handyman_outlined,
      selectedIcon: Icons.handyman,
    ),
    _NavigationItem(
      label: 'Create',
      icon: CupertinoIcons.plus_app,
      selectedIcon: CupertinoIcons.plus_app_fill,
    ),
    _NavigationItem(
      label: 'Reels',
      icon: CupertinoIcons.play_rectangle,
      selectedIcon: CupertinoIcons.play_rectangle_fill,
    ),
    _NavigationItem(
      label: 'Inbox',
      icon: CupertinoIcons.paperplane,
      selectedIcon: CupertinoIcons.paperplane_fill,
    ),
    _NavigationItem(
      label: 'Profile',
      icon: CupertinoIcons.person_crop_circle,
      selectedIcon: CupertinoIcons.person_crop_circle_fill,
    ),
  ];

  @override
  Widget build(BuildContext context) {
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
          appBar: immersive
              ? null
              : AppBar(
                  toolbarHeight: 66,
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
                      IconButton(
                        tooltip: 'Messages',
                        onPressed: () => context.go(AppRoutes.inbox),
                        icon: const Icon(Icons.send_outlined),
                      ),
                      IconButton(
                        tooltip: 'Live Studio',
                        onPressed: () => context.go(AppRoutes.liveStudioPath),
                        icon: const Icon(Icons.sensors_outlined),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 8, right: 24),
                        child: FilledButton.icon(
                          onPressed: () => context.go(AppRoutes.create),
                          icon: const Icon(Icons.add_rounded, size: 19),
                          label: const Text('Create'),
                        ),
                      ),
                    ] else ...[
                      IconButton(
                        tooltip: 'Activity',
                        onPressed: () => context.go(AppRoutes.notifications),
                        icon: const Icon(Icons.notifications_none_rounded),
                      ),
                      IconButton(
                        tooltip: 'Messages',
                        onPressed: () => context.go(AppRoutes.inbox),
                        icon: const Icon(Icons.send_outlined),
                      ),
                      IconButton(
                        tooltip: 'Live Studio',
                        onPressed: () => context.go(AppRoutes.liveStudioPath),
                        icon: const Icon(Icons.sensors_outlined),
                      ),
                      IconButton(
                        tooltip: 'Create',
                        onPressed: () => context.go(AppRoutes.create),
                        icon: const Icon(Icons.add_box_outlined),
                      ),
                      const SizedBox(width: 6),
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
              : useNavigationRail
              ? Row(
                  children: [
                    _buildNavigationRail(context, constraints.maxWidth),
                    VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                    Expanded(child: navigationShell),
                  ],
                )
              : navigationShell,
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
    return NavigationBar(
      selectedIndex: navigationShell.currentIndex,
      onDestinationSelected: (index) => _selectBranch(context, index),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
      indicatorColor: Colors.transparent,
      destinations: [
        for (final item in _items)
          NavigationDestination(
            key: ValueKey('navigation-${item.label.toLowerCase()}'),
            icon: Icon(item.icon),
            selectedIcon: Icon(item.selectedIcon),
            label: item.label,
          ),
      ],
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
      leading: Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 18),
        child: extended ? const SizedBox.shrink() : const _BrandMark(size: 38),
      ),
      destinations: [
        for (final item in _items)
          NavigationRailDestination(
            icon: Icon(item.icon),
            selectedIcon: Icon(item.selectedIcon),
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
