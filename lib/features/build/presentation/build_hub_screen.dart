import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../social/application/social_providers.dart';
import '../../social/domain/social_models.dart';
import '../application/build_providers.dart';
import '../domain/build_models.dart';
import 'daily_coding_problem_screen.dart';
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
    ref.invalidate(dailyCodingProblemsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isWide = MediaQuery.sizeOf(context).width >= 560;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: DefaultTabController(
          initialIndex: _initialTabIndex(widget.initialTab),
          length: 6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
                child: Row(
                  children: [
                    Container(
                      width: 43,
                      height: 43,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        Icons.handyman_outlined,
                        color: colors.onPrimaryContainer,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Builder Space',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.45,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Plan together. Solve problems. Ship real work.',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (isWide)
                      FilledButton.icon(
                        onPressed: () => showCreateProjectSheet(context, ref),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('New project'),
                      )
                    else
                      IconButton.filledTonal(
                        tooltip: 'Start a project',
                        onPressed: () => showCreateProjectSheet(context, ref),
                        icon: const Icon(Icons.add_rounded),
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
                  indicatorSize: TabBarIndicatorSize.label,
                  labelColor: colors.primary,
                  unselectedLabelColor: colors.onSurfaceVariant,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 13),
                  labelStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                  tabs: const [
                    Tab(icon: Icon(Icons.dashboard_outlined, size: 18), text: 'Overview'),
                    Tab(icon: Icon(Icons.rocket_launch_outlined, size: 18), text: 'Projects'),
                    Tab(icon: Icon(Icons.forum_outlined, size: 18), text: 'Questions'),
                    Tab(icon: Icon(Icons.flag_outlined, size: 18), text: 'Challenges'),
                    Tab(icon: Icon(Icons.people_outline_rounded, size: 18), text: 'Developers'),
                    Tab(icon: Icon(Icons.emoji_events_outlined, size: 18), text: 'Rankings'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _BuilderOverviewTab(onRefresh: _refreshAll),
                    _ProjectsTab(onRefresh: _refreshAll),
                    _HelpDeskTab(onRefresh: _refreshAll),
                    _MissionsTab(onRefresh: _refreshAll),
                    const _PeopleTab(),
                    const _LeaderboardTab(),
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
  'projects' => 1,
  'help' || 'questions' || 'community' => 2,
  'missions' || 'problems' => 3,
  'people' || 'builders' => 4,
  'ranks' => 5,
  _ => 0,
};

class _BuilderOverviewTab extends ConsumerWidget {
  const _BuilderOverviewTab({required this.onRefresh});

  final Future<void> Function() onRefresh;

  Future<void> _askForHelp(BuildContext context, WidgetRef ref) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => const CreateHelpRequestSheet(),
    );
    ref.invalidate(helpRequestsProvider);
  }

  void _openTab(BuildContext context, int index) {
    DefaultTabController.of(context).animateTo(index);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(builderProjectsProvider);
    final requests = ref.watch(helpRequestsProvider);
    final missions = ref.watch(devMissionsProvider);

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
        children: [
          _BuilderWelcomeCard(
            onCreateProject: () => showCreateProjectSheet(context, ref),
            onAskForHelp: () => _askForHelp(context, ref),
          ),
          const SizedBox(height: 15),
          const _OverviewImpactCard(),
          const SizedBox(height: 22),
          _OverviewSectionHeader(
            title: 'Projects in motion',
            subtitle: 'The work people are building together',
            actionLabel: 'All projects',
            onAction: () => _openTab(context, 1),
          ),
          const SizedBox(height: 10),
          projects.when(
            loading: () => const _OverviewLoading(),
            error: (error, stackTrace) => _OverviewFailure(
              message: 'Projects could not be loaded.',
              onRetry: () => ref.invalidate(builderProjectsProvider),
            ),
            data: (items) => items.isEmpty
                ? _OverviewEmpty(
                    icon: Icons.rocket_launch_outlined,
                    title: 'Start the first build',
                    message: 'Share an idea, define the roles you need and invite other developers.',
                    actionLabel: 'Create project',
                    onAction: () => showCreateProjectSheet(context, ref),
                  )
                : Column(
                    children: [
                      for (final project in items.take(2))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _ProjectCard(project: project),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          _OverviewSectionHeader(
            title: 'People need a hand',
            subtitle: 'Questions, debugging and code reviews',
            actionLabel: 'Open help desk',
            onAction: () => _openTab(context, 2),
          ),
          const SizedBox(height: 10),
          requests.when(
            loading: () => const _OverviewLoading(),
            error: (error, stackTrace) => _OverviewFailure(
              message: 'Community questions could not be loaded.',
              onRetry: () => ref.invalidate(helpRequestsProvider),
            ),
            data: (items) => items.isEmpty
                ? _OverviewEmpty(
                    icon: Icons.forum_outlined,
                    title: 'Be the first to ask',
                    message: 'Share a technical blocker or help another developer move forward.',
                    actionLabel: 'Ask the community',
                    onAction: () => _askForHelp(context, ref),
                  )
                : Column(
                    children: [
                      for (final request in items.take(2))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _HelpCard(request: request),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          _OverviewSectionHeader(
            title: 'Community challenges',
            subtitle: 'Learn by making something real',
            actionLabel: 'Explore challenges',
            onAction: () => _openTab(context, 3),
          ),
          const SizedBox(height: 10),
          missions.when(
            loading: () => const _OverviewLoading(),
            error: (error, stackTrace) => _OverviewFailure(
              message: 'Challenges could not be loaded.',
              onRetry: () => ref.invalidate(devMissionsProvider),
            ),
            data: (items) => items.isEmpty
                ? const _OverviewEmpty(
                    icon: Icons.flag_outlined,
                    title: 'More missions are on the way',
                    message: 'Community build challenges will appear here.',
                  )
                : _MissionCard(mission: items.first),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 9,
            runSpacing: 9,
            children: [
              OutlinedButton.icon(
                onPressed: () => _openTab(context, 4),
                icon: const Icon(Icons.people_outline_rounded, size: 18),
                label: const Text('Find builders'),
              ),
              OutlinedButton.icon(
                onPressed: () => _openTab(context, 5),
                icon: const Icon(Icons.emoji_events_outlined, size: 18),
                label: const Text('View rankings'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BuilderWelcomeCard extends StatelessWidget {
  const _BuilderWelcomeCard({
    required this.onCreateProject,
    required this.onAskForHelp,
  });

  final VoidCallback onCreateProject;
  final VoidCallback onAskForHelp;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'YOUR BUILD WORKSPACE',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w900,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'Make progress with people who build.',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: -0.75,
              height: 1.12,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'Start a project, get unstuck or contribute to someone else’s work.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 15),
          Wrap(
            spacing: 9,
            runSpacing: 9,
            children: [
              FilledButton.icon(
                onPressed: onCreateProject,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Start a project'),
              ),
              OutlinedButton.icon(
                onPressed: onAskForHelp,
                icon: const Icon(Icons.forum_outlined, size: 17),
                label: const Text('Ask for help'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OverviewImpactCard extends ConsumerWidget {
  const _OverviewImpactCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reputation = ref.watch(builderReputationProvider);
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return reputation.when(
      loading: () => const SizedBox.shrink(),
      error: (error, stackTrace) => const SizedBox.shrink(),
      data: (value) => Container(
        padding: const EdgeInsets.fromLTRB(15, 13, 15, 14),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.bolt_rounded, color: colors.primary, size: 18),
                const SizedBox(width: 6),
                Text(
                  'Your builder impact',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const Spacer(),
                Text(
                  '\${value.points} pts',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _BuilderRewardMetric(
                    value: value.acceptedSolutions,
                    label: 'Solutions',
                  ),
                ),
                Expanded(
                  child: _BuilderRewardMetric(
                    value: value.projectsJoined,
                    label: 'Projects joined',
                  ),
                ),
                Expanded(
                  child: _BuilderRewardMetric(
                    value: value.missionsSubmitted,
                    label: 'Missions sent',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OverviewSectionHeader extends StatelessWidget {
  const _OverviewSectionHeader({
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.25,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          ),
          child: Text(actionLabel),
        ),
      ],
    );
  }
}

class _OverviewEmpty extends StatelessWidget {
  const _OverviewEmpty({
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
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(icon, color: colors.primary, size: 24),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(width: 6),
            IconButton(
              tooltip: actionLabel,
              onPressed: onAction,
              icon: const Icon(Icons.arrow_forward_rounded),
              color: colors.primary,
            ),
          ],
        ],
      ),
    );
  }
}

class _OverviewLoading extends StatelessWidget {
  const _OverviewLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 10),
      child: LinearProgressIndicator(minHeight: 2),
    );
  }
}

class _OverviewFailure extends StatelessWidget {
  const _OverviewFailure({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            message,
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
        ),
        TextButton(
          onPressed: onRetry,
          child: const Text('Retry'),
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

  Future<void> _ask(BuildContext context, WidgetRef ref) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => const CreateHelpRequestSheet(),
    );
    ref.invalidate(helpRequestsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(helpRequestsProvider);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 7),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Questions & help',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      'Debug together. Share a useful answer.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () => _ask(context, ref),
                icon: const Icon(Icons.add_comment_outlined, size: 17),
                label: const Text('Ask'),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: requests.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) => _TabError(
                message: 'Could not load community requests.',
                onRetry: () => ref.invalidate(helpRequestsProvider),
              ),
              data: (items) {
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: [
                    if (items.isEmpty)
                      _OverviewEmpty(
                        icon: Icons.bug_report_outlined,
                        title: 'Every developer gets stuck sometimes.',
                        message: 'Ask a clear question, share a reproducible bug or request a thoughtful code review.',
                        actionLabel: 'Ask the community',
                        onAction: () => _ask(context, ref),
                      )
                    else
                      ...items.map(
                        (request) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _HelpCard(request: request),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: missions.when(
        loading: () => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: const [
            DailyCodingProblemsSection(),
            SizedBox(height: 20),
            Center(child: CircularProgressIndicator()),
          ],
        ),
        error: (error, stackTrace) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            const DailyCodingProblemsSection(),
            const SizedBox(height: 20),
            _TabError(
              message: 'Could not load community missions.',
              onRetry: () => ref.invalidate(devMissionsProvider),
            ),
          ],
        ),
        data: (items) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            const DailyCodingProblemsSection(),
            const SizedBox(height: 22),
            Text(
              'Community missions',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Build to a brief, share what you made and earn contribution credit.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            if (items.isEmpty)
              const _OverviewEmpty(
                icon: Icons.flag_outlined,
                title: 'No active missions right now.',
                message: 'New community build challenges will appear here. Keep shipping your own work.',
              )
            else
              ...items.map(
                (mission) => Padding(
                  padding: const EdgeInsets.only(bottom: 11),
                  child: _MissionCard(mission: mission),
                ),
              ),
          ],
        ),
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
    final currentUserId = ref.watch(socialRepositoryProvider)?.currentUserId;
    final colors = Theme.of(context).colorScheme;

    return Column(
      children: [
        const _BuilderRewardsSummary(),
        Expanded(
          child: leaderboard.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stackTrace) => _TabError(
              message: 'Could not load contribution rankings.',
              onRetry: () => ref.invalidate(builderLeaderboardProvider),
            ),
            data: (items) {
              if (items.isEmpty) {
                return const _EmptyTab(
                  icon: Icons.military_tech_outlined,
                  title: 'Your contribution journey starts here.',
                  message: 'Accepted solutions, real project collaboration and mission submissions build your reputation. Your ranking will appear as the community grows.',
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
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
                        Text(
                          'points',
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                    onTap: () => context.go(
                      person.userId == currentUserId
                          ? AppRoutes.profile
                          : AppRoutes.publicProfilePath(person.userId),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BuilderRewardsSummary extends ConsumerWidget {
  const _BuilderRewardsSummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reputation = ref.watch(builderReputationProvider);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
      child: reputation.when(
        loading: () => const LinearProgressIndicator(minHeight: 2),
        error: (error, stackTrace) => Row(
          children: [
            const Expanded(child: Text('Your contribution score is unavailable.')),
            IconButton(
              tooltip: 'Retry contribution score',
              onPressed: () => ref.invalidate(builderReputationProvider),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        data: (value) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  value.points.toString(),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w900,
                    height: 1,
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    'contribution points',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 11),
            Row(
              children: [
                Expanded(
                  child: _BuilderRewardMetric(
                    value: value.acceptedSolutions,
                    label: 'Accepted solutions',
                  ),
                ),
                Expanded(
                  child: _BuilderRewardMetric(
                    value: value.projectsJoined,
                    label: 'Projects joined',
                  ),
                ),
                Expanded(
                  child: _BuilderRewardMetric(
                    value: value.missionsSubmitted,
                    label: 'Missions',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: colors.outlineVariant),
          ],
        ),
      ),
    );
  }
}

class _BuilderRewardMetric extends StatelessWidget {
  const _BuilderRewardMetric({
    required this.value,
    required this.label,
  });

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value.toString(),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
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
