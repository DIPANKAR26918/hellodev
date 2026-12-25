import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../developers/presentation/developer_directory_screen.dart';
import '../../inbox/presentation/inbox_screen.dart';

/// Combines developer discovery and direct communication into one
/// collaboration destination rather than giving each a separate nav slot.
class ConnectHubScreen extends StatelessWidget {
  const ConnectHubScreen({this.initialTab = 0, super.key});

  final int initialTab;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return DefaultTabController(
      length: 2,
      initialIndex: initialTab.clamp(0, 1).toInt(),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 12, 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Connect',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Explore topics',
                  onPressed: () => context.go(AppRoutes.topicDiscoveryPath),
                  icon: const Icon(Icons.tag_rounded),
                ),
              ],
            ),
          ),
          Material(
            color: colors.surface,
            child: Align(
              alignment: Alignment.centerLeft,
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                dividerColor: colors.outlineVariant,
                indicatorSize: TabBarIndicatorSize.label,
                indicatorWeight: 2,
                labelColor: colors.primary,
                unselectedLabelColor: colors.onSurfaceVariant,
                labelPadding: const EdgeInsets.symmetric(horizontal: 18),
                labelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
                tabs: const [
                  Tab(text: 'People'),
                  Tab(text: 'Messages'),
                ],
              ),
            ),
          ),
          const Expanded(
            child: TabBarView(
              children: [
                DeveloperDirectoryScreen(showAppBar: false),
                InboxScreen(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
