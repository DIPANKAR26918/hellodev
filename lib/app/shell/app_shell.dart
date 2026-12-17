import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../router/app_routes.dart';

class AppShell extends StatelessWidget {
  const AppShell({
    required this.navigationShell,
    this.isImmersive = false,
    super.key,
  });

  static const _wideLayoutBreakpoint = 840.0;
  static const _reelsBranchIndex = 3;

  final StatefulNavigationShell navigationShell;
  final bool isImmersive;

  static const _items = <_NavigationItem>[
    _NavigationItem(
      label: 'Home',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
    ),
    _NavigationItem(
      label: 'Explore',
      icon: Icons.search_rounded,
      selectedIcon: Icons.search_rounded,
    ),
    _NavigationItem(
      label: 'Create',
      icon: Icons.add_box_outlined,
      selectedIcon: Icons.add_box_rounded,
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
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final immersive =
            isImmersive || navigationShell.currentIndex == _reelsBranchIndex;
        final useNavigationRail =
            !immersive && constraints.maxWidth >= _wideLayoutBreakpoint;

        return Scaffold(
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
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'HelloDev',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.8,
                                ),
                          ),
                          Text(
                            'A social space for builders',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                        ],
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
                    _buildNavigationRail(constraints.maxWidth),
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
              : _buildNavigationBar(),
        );
      },
    );
  }

  Widget _buildNavigationBar() {
    return NavigationBar(
      selectedIndex: navigationShell.currentIndex,
      onDestinationSelected: navigationShell.goBranch,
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

  Widget _buildNavigationRail(double availableWidth) {
    final extended = availableWidth >= 1120;

    return NavigationRail(
      extended: extended,
      labelType: extended ? null : NavigationRailLabelType.all,
      minExtendedWidth: 218,
      groupAlignment: -0.72,
      selectedIndex: navigationShell.currentIndex,
      onDestinationSelected: navigationShell.goBranch,
      leading: Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 18),
        child: extended ? const SizedBox.shrink() : const _BrandMark(size: 38),
      ),
      destinations: [
        for (final item in _items)
          NavigationRailDestination(
            key: ValueKey('navigation-${item.label.toLowerCase()}'),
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
