import 'package:flutter/material.dart';

import '../../../app/layout/app_responsive.dart';

import '../../../app/layout/app_adaptive_modal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';

import '../application/build_providers.dart';
import '../domain/build_models.dart';
import 'project_activity_widgets.dart';

class ProjectDetailScreen extends ConsumerWidget {
  const ProjectDetailScreen({required this.projectId, super.key});

  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(builderProjectDetailProvider(projectId));
    return Scaffold(
      appBar: AppBar(title: const Text('Project world')),
      body: asyncValue.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _ProjectLoadError(
          onRetry: () => ref.invalidate(builderProjectDetailProvider(projectId)),
        ),
        data: (detail) => _ProjectDetailBody(detail: detail),
      ),
    );
  }
}

class _ProjectLoadError extends StatelessWidget {
  const _ProjectLoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.cloud_off_rounded, size: 34),
        const SizedBox(height: 10),
        const Text('This build could not be opened.'),
        TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Try again'),
        ),
      ],
    ),
  );
}

class _ProjectDetailBody extends ConsumerWidget {
  const _ProjectDetailBody({required this.detail});

  final BuilderProjectDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = detail.project;
    final colors = Theme.of(context).colorScheme;
    final userId = ref.watch(buildRepositoryProvider)?.currentUserId;
    final isOwner = project.ownerId == userId;
    final isMember = detail.isMember(userId);

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(
        builderProjectDetailProvider(project.id),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AppResponsive.isDesktopWeb(context) ? 1120 : 820,
          ),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 32),
        children: [
          Row(
            children: [
              _ProjectStatus(label: _projectStatus(project.status)),
              const Spacer(),
              if (project.visibility == 'private')
                const Icon(Icons.lock_outline_rounded, size: 17),
            ],
          ),
          const SizedBox(height: 13),
          Text(
            project.title,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: -0.55,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            project.summary,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.45,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 17),
          _ProjectOwnerLine(project: project),
          if (project.description.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text(
              project.description,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.6),
            ),
          ],
          if (project.techStack.isNotEmpty) ...[
            const SizedBox(height: 18),
            const _SectionHeading(title: 'Tech stack'),
            const SizedBox(height: 8),
            _TagWrap(tags: project.techStack),
          ],
          if (project.seekingRoles.isNotEmpty) ...[
            const SizedBox(height: 19),
            const _SectionHeading(title: 'Looking for collaborators'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final role in project.seekingRoles)
                  Chip(
                    avatar: const Icon(Icons.person_add_alt_1_rounded, size: 15),
                    label: Text(role),
                  ),
              ],
            ),
          ],
          if (project.seekingRoles.isNotEmpty || project.techStack.isNotEmpty) ...[
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: () => context.push(
                '${AppRoutes.developerDirectoryPath}?projectId=${Uri.encodeComponent(project.id)}',
              ),
              icon: const Icon(Icons.auto_awesome_rounded),
              label: const Text('Find best-fit collaborators'),
            ),
          ],
          if (project.repositoryUrl != null || project.demoUrl != null) ...[
            const SizedBox(height: 18),
            const _SectionHeading(title: 'Project links'),
            const SizedBox(height: 7),
            if (project.repositoryUrl != null)
              SelectableText('Repository: ${project.repositoryUrl!}'),
            if (project.demoUrl != null)
              SelectableText('Live demo: ${project.demoUrl!}'),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(child: _SectionHeading(title: 'Shared resources')),
              if (isMember)
                TextButton.icon(
                  onPressed: () => AppAdaptiveModal.show<void>(
                    context: context,
                    isScrollControlled: true,
                    showDragHandle: true,
                    builder: (_) => AddProjectResourceSheet(projectId: project.id),
                  ).then((_) => ref.invalidate(
                    builderProjectDetailProvider(project.id),
                  )),
                  icon: const Icon(Icons.add_link_rounded, size: 17),
                  label: const Text('Add link'),
                ),
            ],
          ),
          if (detail.resources.isEmpty)
            Text(
              isMember
                  ? 'Share design files, API docs or other links your team needs.'
                  : 'The team has not shared any resources yet.',
              style: TextStyle(color: colors.onSurfaceVariant),
            )
          else
            for (final resource in detail.resources)
              ProjectResourceTile(resource: resource),
          const SizedBox(height: 22),
          if (!isMember && !isOwner)
            _JoinProjectAction(
              project: project,
              requestStatus: detail.myRequestStatus,
            ),
          if (isOwner && detail.pendingRequests.isNotEmpty) ...[
            _SectionHeading(
              title: 'Collaboration requests',
              trailing: detail.pendingRequests.length.toString(),
            ),
            const SizedBox(height: 9),
            for (final request in detail.pendingRequests)
              _JoinRequestTile(
                request: request,
                projectId: project.id,
              ),
            const SizedBox(height: 18),
          ],
          _SectionHeading(
            title: 'Project team',
            trailing: detail.members.length.toString(),
          ),
          const SizedBox(height: 9),
          if (detail.members.isEmpty)
            Text(
              'No team members yet.',
              style: TextStyle(color: colors.onSurfaceVariant),
            )
          else
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                for (final member in detail.members)
                  _MemberChip(member: member),
              ],
            ),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(child: _SectionHeading(title: 'Build tasks')),
              if (isMember)
                TextButton.icon(
                  onPressed: () => AppAdaptiveModal.show<void>(
                    context: context,
                    isScrollControlled: true,
                    showDragHandle: true,
                    builder: (_) => AddProjectTaskSheet(projectId: project.id),
                  ).then((_) => ref.invalidate(
                    builderProjectDetailProvider(project.id),
                  )),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add task'),
                ),
            ],
          ),
          if (!isMember)
            Text(
              'Join this project to access its shared task board.',
              style: TextStyle(color: colors.onSurfaceVariant),
            )
          else if (detail.tasks.isEmpty)
            Text(
              'No tasks yet. Add the first milestone or action item.',
              style: TextStyle(color: colors.onSurfaceVariant),
            )
          else
            for (final task in detail.tasks)
              _TaskTile(
                task: task,
                canManage: isMember,
                projectId: project.id,
              ),
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(child: _SectionHeading(title: 'Project journey')),
              if (isMember)
                TextButton.icon(
                  onPressed: () => AppAdaptiveModal.show<void>(
                    context: context,
                    isScrollControlled: true,
                    showDragHandle: true,
                    builder: (_) => CreateProjectUpdateSheet(projectId: project.id),
                  ).then((_) {
                    ref.invalidate(builderProjectDetailProvider(project.id));
                    ref.invalidate(communityBuildUpdatesProvider);
                  }),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Post update'),
                ),
            ],
          ),
          if (detail.updates.isEmpty)
            Text(
              isMember
                  ? 'Record your first progress update or milestone.'
                  : 'No journey updates have been published yet.',
              style: TextStyle(color: colors.onSurfaceVariant),
            )
          else
            for (final update in detail.updates)
              ProjectUpdateCard(update: update),
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(child: _SectionHeading(title: 'Team discussion')),
              if (isMember)
                TextButton.icon(
                  onPressed: () => AppAdaptiveModal.show<void>(
                    context: context,
                    isScrollControlled: true,
                    showDragHandle: true,
                    builder: (_) => AddProjectDiscussionSheet(projectId: project.id),
                  ).then((_) => ref.invalidate(
                    builderProjectDetailProvider(project.id),
                  )),
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 17),
                  label: const Text('Add note'),
                ),
            ],
          ),
          if (detail.discussion.isEmpty)
            Text(
              isMember
                  ? 'Start the conversation about the next step.'
                  : 'Join the project to take part in the team discussion.',
              style: TextStyle(color: colors.onSurfaceVariant),
            )
          else
            for (final post in detail.discussion)
              ProjectDiscussionTile(post: post),
          const SizedBox(height: 14),
            ],
          ),
        ),
      ),
    );
  }
}

class _JoinProjectAction extends ConsumerWidget {
  const _JoinProjectAction({
    required this.project,
    required this.requestStatus,
  });

  final BuilderProject project;
  final String? requestStatus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final pending = requestStatus == 'pending';
    final accepted = requestStatus == 'accepted';
    final declined = requestStatus == 'declined';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  accepted
                      ? 'You are on this team'
                      : pending
                          ? 'Request sent'
                          : 'Want to build this together?',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 3),
                Text(
                  accepted
                      ? 'You can now access the shared task board.'
                      : pending
                          ? 'The project owner will review your request.'
                          : 'Send a short note to the project owner.',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (!pending && !accepted)
            FilledButton(
              onPressed: () => AppAdaptiveModal.show<void>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (_) => JoinProjectSheet(project: project),
              ).then((_) => ref.invalidate(
                builderProjectDetailProvider(project.id),
              )),
              child: Text(declined ? 'Request again' : 'Join project'),
            ),
        ],
      ),
    );
  }
}

class JoinProjectSheet extends ConsumerStatefulWidget {
  const JoinProjectSheet({required this.project, super.key});

  final BuilderProject project;

  @override
  ConsumerState<JoinProjectSheet> createState() => _JoinProjectSheetState();
}

class _JoinProjectSheetState extends ConsumerState<JoinProjectSheet> {
  final _message = TextEditingController();
  final _role = TextEditingController(text: 'Contributor');
  bool _busy = false;

  @override
  void dispose() {
    _message.dispose();
    _role.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      final repository = ref.read(buildRepositoryProvider);
      if (repository == null) throw StateError('HelloDev is not connected.');
      await repository.requestToJoinProject(
        projectId: widget.project.id,
        requestedRole: _role.text,
        message: _message.text,
      );
      ref.invalidate(builderProjectDetailProvider(widget.project.id));
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your request could not be sent. Try again.')),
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Request to join ${widget.project.title}',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _role,
            decoration: const InputDecoration(
              labelText: 'How would you contribute?',
              hintText: 'Flutter developer, API testing, UI review',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _message,
            minLines: 3,
            maxLines: 5,
            maxLength: 1000,
            decoration: const InputDecoration(
              labelText: 'Message to the owner (optional)',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Send request'),
          ),
        ],
      ),
    );
  }
}

class _JoinRequestTile extends ConsumerWidget {
  const _JoinRequestTile({
    required this.request,
    required this.projectId,
  });

  final ProjectJoinRequest request;
  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final busy = ValueNotifier<bool>(false);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${request.displayName} · @${request.username}',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Wants to contribute as ${request.requestedRole}',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
          if (request.message.isNotEmpty) ...[
            const SizedBox(height: 7),
            Text(request.message),
          ],
          const SizedBox(height: 9),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    if (busy.value) return;
                    busy.value = true;
                    try {
                      await ref.read(buildRepositoryProvider)?.respondToJoinRequest(
                        requestId: request.id,
                        accept: false,
                      );
                      ref.invalidate(builderProjectDetailProvider(projectId));
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Could not decline the request.')),
                        );
                      }
                    } finally {
                      busy.value = false;
                    }
                  },
                  child: const Text('Decline'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: () async {
                    if (busy.value) return;
                    busy.value = true;
                    try {
                      await ref.read(buildRepositoryProvider)?.respondToJoinRequest(
                        requestId: request.id,
                        accept: true,
                      );
                      ref.invalidate(builderProjectDetailProvider(projectId));
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Could not accept the request.')),
                        );
                      }
                    } finally {
                      busy.value = false;
                    }
                  },
                  child: const Text('Accept'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class AddProjectTaskSheet extends ConsumerStatefulWidget {
  const AddProjectTaskSheet({required this.projectId, super.key});

  final String projectId;

  @override
  ConsumerState<AddProjectTaskSheet> createState() => _AddProjectTaskSheetState();
}

class _AddProjectTaskSheetState extends ConsumerState<AddProjectTaskSheet> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_title.text.trim().length < 3) return;
    setState(() => _busy = true);
    try {
      await ref.read(buildRepositoryProvider)?.addProjectTask(
        projectId: widget.projectId,
        title: _title.text,
        description: _description.text,
      );
      ref.invalidate(builderProjectDetailProvider(widget.projectId));
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not add the task.')),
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Add a build task',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              )),
          const SizedBox(height: 12),
          TextField(
            controller: _title,
            maxLength: 120,
            decoration: const InputDecoration(labelText: 'Task title'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _description,
            maxLength: 1000,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Details (optional)'),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Add task'),
          ),
        ],
      ),
    );
  }
}

class _TaskTile extends ConsumerWidget {
  const _TaskTile({
    required this.task,
    required this.canManage,
    required this.projectId,
  });

  final ProjectTask task;
  final bool canManage;
  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final nextStatus = switch (task.status) {
      'todo' => 'in_progress',
      'in_progress' => 'done',
      _ => 'todo',
    };
    final actionLabel = switch (task.status) {
      'todo' => 'Start',
      'in_progress' => 'Mark done',
      _ => 'Reopen',
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(
            task.status == 'done'
                ? Icons.check_circle_rounded
                : task.status == 'in_progress'
                    ? Icons.timelapse_rounded
                    : Icons.radio_button_unchecked_rounded,
            color: task.status == 'done' ? colors.primary : colors.onSurfaceVariant,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    decoration: task.status == 'done'
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
                if (task.description.isNotEmpty)
                  Text(
                    task.description,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          if (canManage)
            PopupMenuButton<String>(
              tooltip: 'Update task status',
              onSelected: (status) async {
                try {
                  await ref.read(buildRepositoryProvider)?.updateTaskStatus(
                    taskId: task.id,
                    status: status,
                  );
                  ref.invalidate(builderProjectDetailProvider(projectId));
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Could not update the task.')),
                    );
                  }
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: nextStatus,
                  child: Text(actionLabel),
                ),
              ],
              child: Icon(Icons.more_horiz_rounded,
                  color: colors.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}

class _ProjectOwnerLine extends StatelessWidget {
  const _ProjectOwnerLine({required this.project});

  final BuilderProject project;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        CircleAvatar(
          radius: 17,
          backgroundColor: colors.primaryContainer,
          foregroundImage: project.ownerAvatarUrl == null
              ? null
              : NetworkImage(project.ownerAvatarUrl!),
          child: project.ownerAvatarUrl == null
              ? Text(project.ownerName.isEmpty
                  ? 'D'
                  : project.ownerName.characters.first.toUpperCase())
              : null,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            '${project.ownerName}  @${project.ownerUsername}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _MemberChip extends StatelessWidget {
  const _MemberChip({required this.member});

  final ProjectMember member;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: colors.primaryContainer,
            foregroundImage: member.avatarUrl == null
                ? null
                : NetworkImage(member.avatarUrl!),
            child: member.avatarUrl == null
                ? Text(member.displayName.isEmpty
                    ? 'D'
                    : member.displayName.characters.first.toUpperCase(),
                    style: const TextStyle(fontSize: 10))
                : null,
          ),
          const SizedBox(width: 7),
          Text(
            member.displayName,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          if (member.role == 'owner') ...[
            const SizedBox(width: 5),
            Icon(Icons.verified_rounded, size: 13, color: colors.primary),
          ],
        ],
      ),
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
      spacing: 7,
      runSpacing: 7,
      children: [
        for (final tag in tags)
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              child: Text(
                tag,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ProjectStatus extends StatelessWidget {
  const _ProjectStatus({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: colors.onPrimaryContainer,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w800,
            ),
          ),
      ],
    );
  }
}

String _projectStatus(String status) => switch (status) {
  'planning' => 'Planning',
  'paused' => 'Paused',
  'completed' => 'Shipped',
  _ => 'In development',
};
