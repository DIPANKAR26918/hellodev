import 'package:flutter/material.dart';

import '../../../app/layout/app_responsive.dart';

import '../../../app/layout/app_adaptive_modal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/build_providers.dart';
import '../domain/build_models.dart';

class MissionDetailScreen extends ConsumerWidget {
  const MissionDetailScreen({required this.mission, super.key});

  final DevMission mission;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final submissionsAsync = ref.watch(missionSubmissionsProvider(mission.id));
    final userId = ref.watch(buildRepositoryProvider)?.currentUserId;
    final deadline = mission.deadlineAt;
    final isClosed = deadline != null && deadline.isBefore(DateTime.now());

    return Scaffold(
      appBar: AppBar(title: const Text('Dev mission')),
      body: submissionsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: TextButton.icon(
            onPressed: () => ref.invalidate(
              missionSubmissionsProvider(mission.id),
            ),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Could not load submissions. Try again.'),
          ),
        ),
        data: (submissions) {
          final mine = submissions.where((item) => item.userId == userId);
          final mySubmission = mine.isEmpty ? null : mine.first;

          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: AppResponsive.isDesktopWeb(context) ? 1120 : 760,
              ),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
            children: [
              Row(
                children: [
                  _DifficultyPill(difficulty: mission.difficulty),
                  const Spacer(),
                  if (deadline != null)
                    Text(
                      isClosed
                          ? 'Closed'
                          : 'Due ${_formatDate(deadline)}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 13),
              Text(
                mission.title,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                mission.summary,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              if (mission.techStack.isNotEmpty) ...[
                const SizedBox(height: 15),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (final item in mission.techStack)
                      Chip(
                        label: Text(item),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 22),
              Text(
                'The brief',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 7),
              Text(mission.brief, style: const TextStyle(height: 1.6)),
              const SizedBox(height: 19),
              Text(
                'What to include',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 9),
              for (final requirement in mission.requirements)
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 18,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          requirement,
                          style: const TextStyle(height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 19),
              if (mySubmission != null) ...[
                _SubmissionStatusCard(submission: mySubmission),
                const SizedBox(height: 18),
              ] else if (!isClosed) ...[
                FilledButton.icon(
                  onPressed: () => AppAdaptiveModal.show<void>(
                    context: context,
                    isScrollControlled: true,
                    showDragHandle: true,
                    builder: (_) => MissionSubmissionSheet(mission: mission),
                  ).then((_) {
                    ref.invalidate(missionSubmissionsProvider(mission.id));
                    ref.invalidate(builderReputationProvider);
                    ref.invalidate(builderLeaderboardProvider);
                  }),
                  icon: const Icon(Icons.upload_rounded),
                  label: const Text('Submit your build'),
                ),
                const SizedBox(height: 18),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Community submissions',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Text(
                    submissions.length.toString(),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              if (submissions.isEmpty)
                Text(
                  'No one has submitted yet. Set the pace for the community.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                )
              else
                for (final submission in submissions)
                  _SubmissionCard(
                    submission: submission,
                    isMine: submission.userId == userId,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class MissionSubmissionSheet extends ConsumerStatefulWidget {
  const MissionSubmissionSheet({required this.mission, super.key});

  final DevMission mission;

  @override
  ConsumerState<MissionSubmissionSheet> createState() =>
      _MissionSubmissionSheetState();
}

class _MissionSubmissionSheetState
    extends ConsumerState<MissionSubmissionSheet> {
  final _description = TextEditingController();
  final _repositoryUrl = TextEditingController();
  final _demoUrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _description.dispose();
    _repositoryUrl.dispose();
    _demoUrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_description.text.trim().length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Describe what you built in at least 10 characters.'),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(buildRepositoryProvider)?.submitMission(
        missionId: widget.mission.id,
        description: _description.text,
        repositoryUrl: _repositoryUrl.text,
        demoUrl: _demoUrl.text,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Submission failed. You may already have submitted this mission.'),
        ),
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Submit your build',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              'Share what you made and help other builders learn from your approach.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 15),
            TextField(
              controller: _description,
              minLines: 4,
              maxLines: 7,
              maxLength: 1500,
              decoration: const InputDecoration(
                labelText: 'What did you build?',
                hintText: 'Explain the implementation and notable decisions…',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _repositoryUrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Repository URL',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _demoUrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Live demo URL (optional)',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Publish submission'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubmissionStatusCard extends StatelessWidget {
  const _SubmissionStatusCard({required this.submission});

  final MissionSubmission submission;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: colors.primary.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Icon(Icons.task_alt_rounded, color: colors.primary, size: 23),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'You have submitted this mission',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                Text(
                  'Status: ${submission.reviewStatus.replaceAll('_', ' ')}',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SubmissionCard extends StatelessWidget {
  const _SubmissionCard({
    required this.submission,
    required this.isMine,
  });

  final MissionSubmission submission;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isMine
                      ? 'Your submission'
                      : '${submission.displayName}  @${submission.username}',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
              Text(
                submission.reviewStatus.replaceAll('_', ' '),
                style: TextStyle(
                  color: colors.primary,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(submission.description, style: const TextStyle(height: 1.45)),
          if (submission.repositoryUrl != null) ...[
            const SizedBox(height: 7),
            SelectableText('Repository: ${submission.repositoryUrl!}'),
          ],
          if (submission.demoUrl != null) ...[
            const SizedBox(height: 4),
            SelectableText('Demo: ${submission.demoUrl!}'),
          ],
        ],
      ),
    );
  }
}

class _DifficultyPill extends StatelessWidget {
  const _DifficultyPill({required this.difficulty});

  final String difficulty;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        difficulty.toUpperCase(),
        style: TextStyle(
          color: colors.onPrimaryContainer,
          fontWeight: FontWeight.w900,
          fontSize: 10,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

String _formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
