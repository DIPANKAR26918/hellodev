import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../collaboration/presentation/developer_sessions_tab.dart';
import '../../social/application/social_providers.dart';
import '../../social/domain/social_models.dart';
import '../application/build_providers.dart';
import '../domain/build_models.dart';
import 'help_request_detail_screen.dart';
import 'mission_detail_screen.dart';
import 'project_detail_screen.dart';

class BuildHubScreen extends ConsumerStatefulWidget {
  const BuildHubScreen({this.initialTab, super.key});

  final String? initialTab;

  @override
  ConsumerState<BuildHubScreen> createState() => _BuildHubScreenState();
}

class _BuildHubScreenState extends ConsumerState<BuildHubScreen> {
  Future<void> _refreshAll() async {
    ref.invalidate(builderProjectsProvider);
    ref.invalidate(helpRequestsProvider);
    ref.invalidate(devMissionsProvider);
    ref.invalidate(builderReputationProvider);
    ref.invalidate(builderLeaderboardProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: DefaultTabController(
          initialIndex: _initialTabIndex(widget.initialTab),
          length: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'THE BUILDER SPACE',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.primary,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.25,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                'Build together.',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.8,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Find a team, unblock your work and ship something real.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Find developers',
                          onPressed: () => context.push(AppRoutes.developerDirectoryPath),
                          icon: Icon(Icons.person_search_rounded, color: colors.primary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.icon(
                        onPressed: () => showCreateProjectSheet(context, ref),
                        icon: const Icon(Icons.rocket_launch_outlined, size: 18),
                        label: const Text('Start a project'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Material(
                color: colors.surface,
                child: TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  dividerColor: colors.outlineVariant,
                  labelColor: colors.primary,
                  unselectedLabelColor: colors.onSurfaceVariant,
                  labelStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                  tabs: const [
                    Tab(text: 'Projects'),
                    Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.sensors_rounded, size: 16),
                          SizedBox(width: 6),
                          Text('Live Studio'),
                        ],
                      ),
                    ),
                    Tab(text: 'Community'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _ProjectsTab(onRefresh: _refreshAll),
                    const DeveloperSessionsTab(),
                    _CommunityHubTab(
                      initialSection: widget.initialTab,
                      onRefresh: _refreshAll,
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
}

Future<void> showCreateProjectSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const CreateProjectSheet(),
  );
  ref.invalidate(builderProjectsProvider);
}

int _initialTabIndex(String? tab) => switch (tab) {
  'live' || 'sessions' => 1,
  'help' || 'missions' || 'people' || 'ranks' || 'community' => 2,
  _ => 0,
};

int _communitySectionIndex(String? tab) => switch (tab) {
  'missions' => 1,
  'people' => 2,
  'ranks' => 3,
  _ => 0,
};

class _CommunityHubTab extends StatelessWidget {
  const _CommunityHubTab({
    required this.initialSection,
    required this.onRefresh,
  });

  final String? initialSection;
  final Future<void> Function() onRefresh;

  Future<void> _askCommunity(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const CreateHelpRequestSheet(),
    );
    await onRefresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DefaultTabController(
      length: 4,
      initialIndex: _communitySectionIndex(initialSection),
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: _ReputationSummary(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 13, 18, 9),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Grow together.',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Get help, take on challenges and meet builders.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.tonalIcon(
                  onPressed: () => _askCommunity(context),
                  icon: const Icon(Icons.add_comment_outlined, size: 17),
                  label: const Text('Ask'),
                ),
              ],
            ),
          ),
          Material(
            color: colors.surface,
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              dividerColor: colors.outlineVariant,
              labelColor: colors.primary,
              unselectedLabelColor: colors.onSurfaceVariant,
              labelStyle: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
              tabs: const [
                Tab(text: 'Help desk'),
                Tab(text: 'Missions'),
                Tab(text: 'People'),
                Tab(text: 'Ranks'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _HelpDeskTab(onRefresh: onRefresh),
                _MissionsTab(onRefresh: onRefresh),
                const _PeopleTab(),
                const _LeaderboardTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReputationSummary extends ConsumerWidget {
  const _ReputationSummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final reputation = ref.watch(builderReputationProvider);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.52),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.primary.withValues(alpha: 0.12)),
      ),
      child: reputation.when(
        loading: () => const SizedBox(
          height: 36,
          child: Center(
            child: LinearProgressIndicator(minHeight: 2),
          ),
        ),
        error: (error, stackTrace) => Row(
          children: [
            Icon(Icons.insights_rounded, color: colors.primary, size: 20),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                'Your contributions will appear here.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
        data: (value) => Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 14,
          runSpacing: 10,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.bolt_rounded, color: colors.primary, size: 23),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value.points.toString(),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        height: 1,
                      ),
                    ),
                    Text(
                      'contribution points',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            _MiniStat(value: value.acceptedSolutions, label: 'Solutions'),
            _MiniStat(value: value.projectsJoined, label: 'Builds joined'),
            _MiniStat(value: value.missionsSubmitted, label: 'Missions'),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          value.toString(),
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
            fontSize: 9.5,
          ),
        ),
      ],
    );
  }
}

class _ProjectsTab extends ConsumerWidget {
  const _ProjectsTab({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(builderProjectsProvider);
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: projects.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _TabError(
          message: 'Could not load projects.',
          onRetry: () => ref.invalidate(builderProjectsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return _EmptyTab(
              icon: Icons.rocket_launch_outlined,
              title: 'The next great build starts here.',
              message: 'Create a project, invite collaborators and turn an idea into something people can use.',
              actionLabel: 'Start a project',
              onAction: () => showCreateProjectSheet(context, ref),
            );
          }
          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            itemCount: items.length,
            separatorBuilder: (_, index) => const SizedBox(height: 11),
            itemBuilder: (context, index) => _ProjectCard(project: items[index]),
          );
        },
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({required this.project});

  final BuilderProject project;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        borderRadius: BorderRadius.circular(17),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ProjectDetailScreen(projectId: project.id),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _StatusPill(label: _statusLabel(project.status)),
                  const Spacer(),
                  Icon(Icons.people_outline_rounded,
                      size: 17, color: colors.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Text('Open to collaborate',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      )),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                project.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.25,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                project.summary,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              if (project.techStack.isNotEmpty) ...[
                const SizedBox(height: 11),
                _TagWrap(tags: project.techStack.take(4).toList()),
              ],
              if (project.seekingRoles.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'LOOKING FOR',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: colors.primary,
                    letterSpacing: 0.8,
                    fontSize: 9.5,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  project.seekingRoles.join('  ·  '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 13),
              Row(
                children: [
                  _SmallAvatar(
                    name: project.ownerName,
                    imageUrl: project.ownerAvatarUrl,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${project.ownerName}  @${project.ownerUsername}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    'Open build',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Icon(Icons.arrow_forward_rounded,
                      size: 16, color: colors.primary),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HelpDeskTab extends ConsumerWidget {
  const _HelpDeskTab({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(helpRequestsProvider);
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: requests.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _TabError(
          message: 'Could not load community requests.',
          onRetry: () => ref.invalidate(helpRequestsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return _EmptyTab(
              icon: Icons.bug_report_outlined,
              title: 'Every developer gets stuck sometimes.',
              message: 'Ask a clear question, share a reproducible bug or request a thoughtful code review.',
              actionLabel: 'Ask the community',
              onAction: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (_) => const CreateHelpRequestSheet(),
              ).then((_) => ref.invalidate(helpRequestsProvider)),
            );
          }
          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            itemCount: items.length,
            separatorBuilder: (_, index) => const SizedBox(height: 10),
            itemBuilder: (context, index) => _HelpCard(request: items[index]),
          );
        },
      ),
    );
  }
}

class _HelpCard extends StatelessWidget {
  const _HelpCard({required this.request});

  final HelpRequest request;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final label = switch (request.requestType) {
      'debug' => 'DEBUG',
      'code_review' => 'CODE REVIEW',
      _ => 'QUESTION',
    };
    final icon = switch (request.requestType) {
      'debug' => Icons.bug_report_outlined,
      'code_review' => Icons.rate_review_outlined,
      _ => Icons.help_outline_rounded,
    };

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => HelpRequestDetailScreen(requestId: request.id),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: colors.primary, size: 17),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.7,
                    ),
                  ),
                  const Spacer(),
                  _StatusPill(label: request.status == 'in_progress'
                      ? 'In progress'
                      : 'Open'),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                request.title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                request.description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              if (request.techStack.isNotEmpty) ...[
                const SizedBox(height: 10),
                _TagWrap(tags: request.techStack.take(4).toList()),
              ],
              const SizedBox(height: 11),
              Row(
                children: [
                  _SmallAvatar(
                    name: request.authorName,
                    imageUrl: request.authorAvatarUrl,
                    size: 26,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${request.authorName}  @${request.authorUsername}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    'Help out',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Icon(Icons.arrow_forward_rounded,
                      color: colors.primary, size: 16),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MissionsTab extends ConsumerWidget {
  const _MissionsTab({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final missions = ref.watch(devMissionsProvider);
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: missions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _TabError(
          message: 'Could not load missions.',
          onRetry: () => ref.invalidate(devMissionsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const _EmptyTab(
              icon: Icons.flag_outlined,
              title: 'No active missions right now.',
              message: 'New build challenges will appear here. Keep building in the meantime.',
            );
          }
          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            itemCount: items.length,
            separatorBuilder: (_, index) => const SizedBox(height: 11),
            itemBuilder: (context, index) => _MissionCard(mission: items[index]),
          );
        },
      ),
    );
  }
}

class _MissionCard extends StatelessWidget {
  const _MissionCard({required this.mission});

  final DevMission mission;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final deadline = mission.deadlineAt;
    final daysLeft = deadline?.difference(DateTime.now()).inDays;

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        borderRadius: BorderRadius.circular(17),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => MissionDetailScreen(mission: mission),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.flag_rounded,
                        color: colors.primary, size: 21),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      mission.difficulty.toUpperCase(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ),
                  if (daysLeft != null)
                    Text(
                      daysLeft < 0 ? 'Closed' : daysLeft == 0 ? 'Due today' : '$daysLeft days left',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: daysLeft < 0 ? colors.error : colors.onSurfaceVariant,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                mission.title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.45,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                mission.summary,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              if (mission.techStack.isNotEmpty) ...[
                const SizedBox(height: 11),
                _TagWrap(tags: mission.techStack.take(4).toList()),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    'View brief and submit',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const Spacer(),
                  Icon(Icons.arrow_forward_rounded,
                      color: colors.primary, size: 17),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PeopleTab extends ConsumerStatefulWidget {
  const _PeopleTab();

  @override
  ConsumerState<_PeopleTab> createState() => _PeopleTabState();
}

class _PeopleTabState extends ConsumerState<_PeopleTab> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final results = _query.isEmpty
        ? ref.watch(suggestedCreatorsProvider)
        : ref.watch(creatorSearchProvider(_query));
    final colors = Theme.of(context).colorScheme;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _query.isEmpty ? 'Suggested builders' : 'Search results',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => context.go(AppRoutes.topicDiscoveryPath),
                icon: const Icon(Icons.tag_rounded, size: 16),
                label: const Text('Topics'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _controller,
            onChanged: (value) => setState(() => _query = value.trim()),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Find a developer by username',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _controller.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
        ),
        Expanded(
          child: results.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stackTrace) => Center(
              child: Text(
                'Could not load developers. Pull to retry.',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            ),
            data: (creators) {
              if (creators.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(
                      _query.isEmpty
                          ? 'More builders will appear as the community grows.'
                          : 'No developer found for “$_query”.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: creators.length,
                separatorBuilder: (_, index) =>
                    Divider(height: 1, color: colors.outlineVariant),
                itemBuilder: (context, index) =>
                    _BuilderPersonTile(creator: creators[index]),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BuilderPersonTile extends StatelessWidget {
  const _BuilderPersonTile({required this.creator});

  final SocialCreator creator;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 5),
      leading: _SmallAvatar(
        name: creator.displayName,
        imageUrl: creator.avatarUrl,
        size: 42,
      ),
      title: Text(
        creator.displayName,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(
        '@${creator.username}${creator.bio.isEmpty ? '' : ' · ${creator.bio}'}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Icon(Icons.chevron_right_rounded,
          color: colors.onSurfaceVariant),
      onTap: () => context.go(AppRoutes.publicProfilePath(creator.id)),
    );
  }
}

class _LeaderboardTab extends ConsumerWidget {
  const _LeaderboardTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final leaderboard = ref.watch(builderLeaderboardProvider);
    final colors = Theme.of(context).colorScheme;

    return leaderboard.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => _TabError(
        message: 'Could not load contribution rankings.',
        onRetry: () => ref.invalidate(builderLeaderboardProvider),
      ),
      data: (items) {
        if (items.isEmpty) {
          return const _EmptyTab(
            icon: Icons.military_tech_outlined,
            title: 'Reputation is earned here.',
            message: 'Accepted solutions, real project collaboration and mission submissions will build the community leaderboard.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          itemCount: items.length,
          separatorBuilder: (_, index) =>
              Divider(height: 1, color: colors.outlineVariant),
          itemBuilder: (context, index) {
            final person = items[index];
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
              leading: SizedBox(
                width: 48,
                child: Row(
                  children: [
                    Text(
                      '#${index + 1}',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(width: 5),
                    _SmallAvatar(
                      name: person.displayName,
                      imageUrl: person.avatarUrl,
                      size: 31,
                    ),
                  ],
                ),
              ),
              title: Text(
                person.displayName,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                '@${person.username} · ${person.acceptedSolutions} accepted solutions',
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    person.points.toString(),
                    style: TextStyle(
                      color: colors.primary,
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                    ),
                  ),
                  Text('points',
                      style: TextStyle(color: colors.onSurfaceVariant, fontSize: 10)),
                ],
              ),
              onTap: () => context.go(AppRoutes.publicProfilePath(person.userId)),
            );
          },
        );
      },
    );
  }
}

class _TagWrap extends StatelessWidget {
  const _TagWrap({required this.tags});

  final List<String> tags;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final tag in tags)
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: Text(
                tag,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colors.onPrimaryContainer,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _SmallAvatar extends StatelessWidget {
  const _SmallAvatar({
    required this.name,
    required this.imageUrl,
    this.size = 30,
  });

  final String name;
  final String? imageUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: colors.primaryContainer,
      foregroundImage: imageUrl == null ? null : NetworkImage(imageUrl!),
      child: imageUrl == null
          ? Text(
              name.isEmpty ? 'D' : name.characters.first.toUpperCase(),
              style: TextStyle(
                color: colors.onPrimaryContainer,
                fontWeight: FontWeight.w900,
                fontSize: size * 0.39,
              ),
            )
          : null,
    );
  }
}

class _EmptyTab extends StatelessWidget {
  const _EmptyTab({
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
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 80),
        Icon(icon, color: colors.primary, size: 36),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(height: 7),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 34),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 18),
          Center(
            child: FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(actionLabel!),
            ),
          ),
        ],
      ],
    );
  }
}

class _TabError extends StatelessWidget {
  const _TabError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_off_rounded, color: colors.onSurfaceVariant, size: 30),
          const SizedBox(height: 10),
          Text(message, style: TextStyle(color: colors.onSurfaceVariant)),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}

String _statusLabel(String status) => switch (status) {
  'planning' => 'Planning',
  'paused' => 'Paused',
  'completed' => 'Shipped',
  _ => 'In development',
};

class CreateProjectSheet extends ConsumerStatefulWidget {
  const CreateProjectSheet({
    super.key,
    this.initialTitle = '',
    this.initialSummary = '',
    this.initialDescription = '',
    this.initialTechStack = const <String>[],
    this.initialRepositoryUrl = '',
    this.initialDemoUrl = '',
    this.onCreated,
  });

  final String initialTitle;
  final String initialSummary;
  final String initialDescription;
  final List<String> initialTechStack;
  final String initialRepositoryUrl;
  final String initialDemoUrl;
  final ValueChanged<String>? onCreated;

  @override
  ConsumerState<CreateProjectSheet> createState() => _CreateProjectSheetState();
}

class _CreateProjectSheetState extends ConsumerState<CreateProjectSheet> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _summary = TextEditingController();
  final _description = TextEditingController();
  final _stack = TextEditingController();
  final _roles = TextEditingController();
  final _repo = TextEditingController();
  final _demo = TextEditingController();
  String _status = 'in_progress';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _title.text = widget.initialTitle;
    _summary.text = widget.initialSummary;
    _description.text = widget.initialDescription;
    _stack.text = widget.initialTechStack.join(', ');
    _repo.text = widget.initialRepositoryUrl;
    _demo.text = widget.initialDemoUrl;
  }

  @override
  void dispose() {
    _title.dispose();
    _summary.dispose();
    _description.dispose();
    _stack.dispose();
    _roles.dispose();
    _repo.dispose();
    _demo.dispose();
    super.dispose();
  }

  List<String> _split(String value) => value
      .split(',')
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .take(12)
      .toSet()
      .toList(growable: false);

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final repository = ref.read(buildRepositoryProvider);
      if (repository == null) throw StateError('HelloDev is not connected.');
      final id = await repository.createProject(
        title: _title.text,
        summary: _summary.text,
        description: _description.text,
        techStack: _split(_stack.text),
        seekingRoles: _split(_roles.text),
        status: _status,
        visibility: 'public',
        repositoryUrl: _repo.text,
        demoUrl: _demo.text,
      );
      ref.invalidate(builderProjectsProvider);
      ref.invalidate(builderProjectDetailProvider(id));
      if (mounted) {
        Navigator.of(context).pop();
        widget.onCreated?.call(id);
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not create the project. Check your connection and try again.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Start a project',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  )),
              const SizedBox(height: 5),
              Text(
                'Give other builders enough context to see where they can help.',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _title,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'Project name'),
                validator: (value) => (value?.trim().length ?? 0) < 3
                    ? 'Use at least 3 characters.'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _summary,
                maxLength: 180,
                decoration: const InputDecoration(labelText: 'One-line summary'),
                validator: (value) => (value?.trim().length ?? 0) < 10
                    ? 'Add a little more context (10+ characters).'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _description,
                maxLines: 4,
                maxLength: 5000,
                decoration: const InputDecoration(
                  labelText: 'What are you building?',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _stack,
                decoration: const InputDecoration(
                  labelText: 'Tech stack',
                  hintText: 'Flutter, Supabase, Dart',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _roles,
                decoration: const InputDecoration(
                  labelText: 'Looking for',
                  hintText: 'UI designer, backend developer, testers',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Current status'),
                items: const [
                  DropdownMenuItem(value: 'planning', child: Text('Planning')),
                  DropdownMenuItem(value: 'in_progress', child: Text('In development')),
                  DropdownMenuItem(value: 'paused', child: Text('Paused')),
                  DropdownMenuItem(value: 'completed', child: Text('Completed')),
                ],
                onChanged: (value) => setState(() => _status = value ?? _status),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _repo,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Repository URL (optional)',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _demo,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Live demo URL (optional)'),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Publish project'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CreateHelpRequestSheet extends ConsumerStatefulWidget {
  const CreateHelpRequestSheet({super.key});

  @override
  ConsumerState<CreateHelpRequestSheet> createState() => _CreateHelpRequestSheetState();
}

class _CreateHelpRequestSheetState extends ConsumerState<CreateHelpRequestSheet> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _stack = TextEditingController();
  final _code = TextEditingController();
  final _repo = TextEditingController();
  String _type = 'question';
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _stack.dispose();
    _code.dispose();
    _repo.dispose();
    super.dispose();
  }

  List<String> _split(String value) => value
      .split(',')
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .take(12)
      .toSet()
      .toList(growable: false);

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final repository = ref.read(buildRepositoryProvider);
      if (repository == null) throw StateError('HelloDev is not connected.');
      await repository.createHelpRequest(
        requestType: _type,
        title: _title.text,
        description: _description.text,
        techStack: _split(_stack.text),
        codeSnippet: _code.text,
        repositoryUrl: _repo.text,
      );
      ref.invalidate(helpRequestsProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not publish your request. Try again.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Ask the community',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  )),
              const SizedBox(height: 5),
              Text(
                'A clear problem statement helps other developers give useful answers.',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'What do you need?'),
                items: const [
                  DropdownMenuItem(value: 'question', child: Text('Technical question')),
                  DropdownMenuItem(value: 'debug', child: Text('Debug a problem')),
                  DropdownMenuItem(value: 'code_review', child: Text('Code review')),
                ],
                onChanged: (value) => setState(() => _type = value ?? _type),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _title,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Title'),
                validator: (value) => (value?.trim().length ?? 0) < 8
                    ? 'Use at least 8 characters.'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _description,
                minLines: 4,
                maxLines: 7,
                maxLength: 5000,
                decoration: const InputDecoration(
                  labelText: 'Describe the issue and what you already tried',
                  alignLabelWithHint: true,
                ),
                validator: (value) => (value?.trim().length ?? 0) < 20
                    ? 'Add at least 20 characters.'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _stack,
                decoration: const InputDecoration(
                  labelText: 'Tech stack',
                  hintText: 'Flutter, Dart, Supabase',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _code,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Code snippet (optional)',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _repo,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Repository / issue URL (optional)'),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Publish request'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
