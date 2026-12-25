import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../../app/layout/app_adaptive_modal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../social/application/social_providers.dart';
import '../application/build_providers.dart';
import '../domain/build_models.dart';
import 'community_build_activity.dart';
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
    ref.invalidate(myBuilderProjectsProvider);
    ref.invalidate(communityBuildUpdatesProvider);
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

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kIsWeb ? 1240 : 960),
        child: DefaultTabController(
          initialIndex: _initialTabIndex(widget.initialTab),
          length: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 9, 12, 7),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Build',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'Start a world',
                      visualDensity: VisualDensity.compact,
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
                  indicatorWeight: 2,
                  labelColor: colors.primary,
                  unselectedLabelColor: colors.onSurfaceVariant,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 14),
                  labelStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                  tabs: const [
                    Tab(text: 'Worlds'),
                    Tab(text: 'Help'),
                    Tab(text: 'Missions'),
                    Tab(text: 'Impact'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _ProjectsTab(onRefresh: _refreshAll),
                    _HelpDeskTab(onRefresh: _refreshAll),
                    _MissionsTab(onRefresh: _refreshAll),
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
  await AppAdaptiveModal.show<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const CreateProjectSheet(),
  );
  ref.invalidate(builderProjectsProvider);
  ref.invalidate(myBuilderProjectsProvider);
}

int _initialTabIndex(String? tab) => switch (tab) {
  'help' || 'questions' || 'community' => 1,
  'missions' || 'problems' => 2,
  'ranks' || 'impact' => 3,
  _ => 0,
};

class _ProjectsTab extends ConsumerWidget {
  const _ProjectsTab({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final publicProjects = ref.watch(builderProjectsProvider);
    final myProjects = ref.watch(myBuilderProjectsProvider);

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: publicProjects.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _TabError(
          message: 'Could not load worlds.',
          onRetry: () {
            ref.invalidate(builderProjectsProvider);
            ref.invalidate(myBuilderProjectsProvider);
          },
        ),
        data: (communityProjects) {
          final ownProjects = myProjects.maybeWhen(
            data: (projects) => projects,
            orElse: () => const <BuilderProject>[],
          );
          final ownProjectIds = ownProjects.map((project) => project.id).toSet();
          final discoverableProjects = communityProjects
              .where((project) => !ownProjectIds.contains(project.id))
              .toList(growable: false);

          return CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (ownProjects.isNotEmpty) ...[
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 9),
                  sliver: SliverToBoxAdapter(
                    child: _ProjectListHeading(
                      title: 'YOUR WORLDS',
                      subtitle: 'Projects you lead',
                    ),
                  ),
                ),
                _ProjectListSliver(projects: ownProjects),
              ],
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 13),
                sliver: SliverToBoxAdapter(
                  child: CommunityBuildActivity(),
                ),
              ),
              if (discoverableProjects.isNotEmpty) ...[
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(16, 3, 16, 9),
                  sliver: SliverToBoxAdapter(
                    child: _ProjectListHeading(
                      title: 'EXPLORE WORLDS',
                      subtitle: 'Open projects from the community',
                    ),
                  ),
                ),
                _ProjectListSliver(projects: discoverableProjects),
              ] else if (ownProjects.isEmpty && myProjects.hasValue)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: _EmptyProjectState(
                      icon: Icons.rocket_launch_outlined,
                      title: 'No worlds yet',
                      message:
                          'Start a project, bring in collaborators and make your progress visible.',
                      actionLabel: 'Create your first world',
                      onAction: () => showCreateProjectSheet(context, ref),
                    ),
                  ),
                )
              else if (ownProjects.isEmpty && myProjects.isLoading)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ProjectListHeading extends StatelessWidget {
  const _ProjectListHeading({
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.labelSmall?.copyWith(
            color: colors.primary,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.75,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _ProjectListSliver extends StatelessWidget {
  const _ProjectListSliver({required this.projects});

  final List<BuilderProject> projects;

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 23),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final columns = !kIsWeb || constraints.crossAxisExtent < 760
              ? 1
              : constraints.crossAxisExtent >= 1120
              ? 3
              : 2;

          if (columns == 1) {
            return SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => Padding(
                  padding: EdgeInsets.only(
                    bottom: index == projects.length - 1 ? 0 : 11,
                  ),
                  child: _ProjectCard(project: projects[index]),
                ),
                childCount: projects.length,
              ),
            );
          }

          return SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisExtent: 252,
              crossAxisSpacing: 13,
              mainAxisSpacing: 13,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => _ProjectCard(project: projects[index]),
              childCount: projects.length,
            ),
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
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ProjectDetailScreen(projectId: project.id),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _StatusPill(label: _statusLabel(project.status)),
              const SizedBox(height: 7),
              Text(
                project.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.25,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                project.summary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              if (project.techStack.isNotEmpty) ...[
                const SizedBox(height: 9),
                _TagWrap(tags: project.techStack.take(3).toList()),
              ],
              if (project.seekingRoles.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Needs: ${project.seekingRoles.take(3).join(' · ')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  _SmallAvatar(
                    name: project.ownerName,
                    imageUrl: project.ownerAvatarUrl,
                    size: 26,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '@${project.ownerUsername}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Icon(Icons.arrow_forward_rounded,
                      size: 17, color: colors.primary),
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
    await AppAdaptiveModal.show<void>(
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

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 9, 16, 5),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Help requests',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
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
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                  children: [
                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 38, horizontal: 24),
                        child: Column(
                          children: [
                            Icon(
                              Icons.forum_outlined,
                              size: 30,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'No questions yet',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Ask about a bug or request a code review.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextButton.icon(
                              onPressed: () => _ask(context, ref),
                              icon: const Icon(Icons.add_rounded, size: 17),
                              label: const Text('Ask a question'),
                            ),
                          ],
                        ),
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
                maxLines: 2,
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

class _MissionsTab extends ConsumerWidget {
  const _MissionsTab({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final missions = ref.watch(devMissionsProvider);
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: missions.when(
        loading: () => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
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
            const SizedBox(height: 16),
            Text(
              'Community missions',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 10),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 8),
                child: Text(
                  'No active missions right now.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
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
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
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
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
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
                    'View mission',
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
                    'points',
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
                    label: 'Solutions',
                  ),
                ),
                Expanded(
                  child: _BuilderRewardMetric(
                    value: value.projectsJoined,
                    label: 'Projects',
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


class _EmptyProjectState extends StatelessWidget {
  const _EmptyProjectState({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: colors.primary, size: 36),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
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
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: onAction,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(actionLabel),
        ),
      ],
    );
  }
}

class _EmptyTab extends StatelessWidget {
  const _EmptyTab({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 36),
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
      ref.invalidate(myBuilderProjectsProvider);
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
