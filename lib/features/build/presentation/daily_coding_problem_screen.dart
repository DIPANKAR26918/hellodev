import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../application/build_providers.dart';
import '../domain/daily_coding_problem.dart';

class DailyCodingProblemsSection extends ConsumerWidget {
  const DailyCodingProblemsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final problems = ref.watch(dailyCodingProblemsProvider);
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.local_fire_department_rounded,
                color: colors.primary, size: 19),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                "Today's hot problems",
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            Text(
              'AUTO-UPDATED',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.primary,
                letterSpacing: 0.7,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Fresh picks from public competitive-programming feeds.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        problems.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
          error: (error, stackTrace) => _DailyProblemNotice(
            icon: Icons.sync_problem_rounded,
            message: 'The daily problem feed is temporarily unavailable.',
            actionLabel: 'Retry',
            onAction: () => ref.invalidate(dailyCodingProblemsProvider),
          ),
          data: (items) {
            if (items.isEmpty) {
              return const _DailyProblemNotice(
                icon: Icons.calendar_today_outlined,
                message: 'The next Codeforces problem set will appear here after the daily sync is configured.',
              );
            }
            return Column(
              children: items.take(8).map(
                (problem) => Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: _DailyProblemCard(problem: problem),
                ),
              ).toList(growable: false),
            );
          },
        ),
      ],
    );
  }
}

class _DailyProblemNotice extends StatelessWidget {
  const _DailyProblemNotice({
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(icon, color: colors.onSurfaceVariant, size: 19),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ),
          if (onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

class _DailyProblemCard extends ConsumerWidget {
  const _DailyProblemCard({required this.problem});

  final DailyCodingProblem problem;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(15),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    "TODAY'S HOT PROBLEM",
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontSize: 9,
                      letterSpacing: 0.45,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  problem.sourceLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              problem.name,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 5),
            Wrap(
              spacing: 7,
              runSpacing: 6,
              children: [
                _ProblemMetaChip(label: problem.difficultyLabel),
                if (problem.rating != null)
                  _ProblemMetaChip(label: 'Rating ${problem.rating}'),
                _ProblemMetaChip(label: '${problem.solvedCount} accepted'),
              ],
            ),
            if (problem.tags.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                problem.tags.take(4).join('  ·  '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 11),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => DailyProblemWorkspaceScreen(problem: problem),
                      ),
                    ),
                    icon: const Icon(Icons.code_rounded, size: 17),
                    label: const Text('Solve in HelloDev'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Open original problem',
                  onPressed: () {
                    unawaited(
                      _openDailyProblemSource(context, ref, problem),
                    );
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              "Today's pick from ${problem.sourceLabel}. Official statement and verdict remain with the source.",
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _openDailyProblemSource(
  BuildContext context,
  WidgetRef ref,
  DailyCodingProblem problem,
) async {
  try {
    final repository = ref.read(buildRepositoryProvider);
    try {
      await repository?.recordDailyProblemSourceClick(problem.id);
    } catch (_) {
      // Analytics must never block access to the original problem.
    }
    final opened = await launchUrl(
      Uri.parse(problem.sourceUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the original problem.')),
      );
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the original problem.')),
      );
    }
  }
}

class _ProblemMetaChip extends StatelessWidget {
  const _ProblemMetaChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.onSurfaceVariant,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class DailyProblemWorkspaceScreen extends ConsumerStatefulWidget {
  const DailyProblemWorkspaceScreen({required this.problem, super.key});

  final DailyCodingProblem problem;

  @override
  ConsumerState<DailyProblemWorkspaceScreen> createState() =>
      _DailyProblemWorkspaceScreenState();
}

class _DailyProblemWorkspaceScreenState
    extends ConsumerState<DailyProblemWorkspaceScreen> {
  static const _languages = <String, String>{
    'Python 3': 'python',
    'C++17': 'cpp',
    'Java 17': 'java',
    'JavaScript': 'javascript',
    'Dart': 'dart',
  };

  final TextEditingController _codeController = TextEditingController();
  String _language = 'python';
  bool _loadingDraft = true;
  bool _saving = false;
  bool _openingSource = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadDraft());
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _loadDraft() async {
    try {
      final repository = ref.read(buildRepositoryProvider);
      if (repository == null) return;
      final code = await repository.fetchDailyProblemDraft(widget.problem.id);
      if (!mounted) return;
      if (code != null) _codeController.text = code;
    } catch (_) {
      // Draft loading is best-effort; the editor remains usable.
    } finally {
      if (mounted) setState(() => _loadingDraft = false);
    }
  }

  Future<void> _saveDraft() async {
    final repository = ref.read(buildRepositoryProvider);
    if (repository == null) {
      _showMessage('Connect to HelloDev and sign in to save a draft.');
      return;
    }
    setState(() => _saving = true);
    try {
      await repository.saveDailyProblemDraft(
        problemId: widget.problem.id,
        language: _language,
        sourceCode: _codeController.text,
      );
      _showMessage('Draft saved to your HelloDev account.');
    } catch (_) {
      _showMessage('Could not save this draft. Check your connection.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openSource() async {
    final repository = ref.read(buildRepositoryProvider);
    setState(() => _openingSource = true);
    try {
      try {
        await repository?.recordDailyProblemSourceClick(widget.problem.id);
      } catch (_) {
        // Keep the original problem accessible when click analytics are offline.
      }
      final opened = await launchUrl(
        Uri.parse(widget.problem.sourceUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) _showMessage('Could not open the original problem.');
    } catch (_) {
      _showMessage('Could not open the original problem.');
    } finally {
      if (mounted) setState(() => _openingSource = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final problem = widget.problem;
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Daily coding problem')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Text(
              "TODAY'S HOT PROBLEM FROM ${problem.sourceLabel.toUpperCase()}",
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.primary,
                letterSpacing: 0.65,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              problem.name,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                _ProblemMetaChip(label: problem.difficultyLabel),
                if (problem.rating != null)
                  _ProblemMetaChip(label: 'Rating ${problem.rating}'),
                ...problem.tags.take(5).map((tag) => _ProblemMetaChip(label: tag)),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.link_rounded, size: 17, color: colors.primary),
                      const SizedBox(width: 7),
                      Text(
                        'Original statement & judge',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'The source keeps ownership of its statement and official test system. Open the original problem, then keep your working solution in this editor.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _openingSource ? null : _openSource,
                    icon: _openingSource
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.open_in_new_rounded, size: 17),
                    label: const Text('Read problem on Codeforces'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Your solution draft',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                DropdownButton<String>(
                  value: _language,
                  underline: const SizedBox.shrink(),
                  items: _languages.entries.map(
                    (entry) => DropdownMenuItem(
                      value: entry.value,
                      child: Text(entry.key),
                    ),
                  ).toList(growable: false),
                  onChanged: _loadingDraft
                      ? null
                      : (value) {
                          if (value != null) setState(() => _language = value);
                        },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: TextField(
                controller: _codeController,
                minLines: 12,
                maxLines: 24,
                keyboardType: TextInputType.multiline,
                autocorrect: false,
                enableSuggestions: false,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  height: 1.5,
                ),
                decoration: InputDecoration(
                  hintText: _loadingDraft ? 'Loading saved draft…' : '// Write your solution here',
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.all(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _saving || _loadingDraft ? null : _saveDraft,
              icon: _saving
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined, size: 18),
              label: Text(_saving ? 'Saving draft…' : 'Save draft'),
            ),
            const SizedBox(height: 7),
            OutlinedButton.icon(
              onPressed: _openingSource ? null : _openSource,
              icon: const Icon(Icons.fact_check_outlined, size: 18),
              label: const Text('Open Codeforces to submit & verify'),
            ),
            const SizedBox(height: 6),
            Text(
              'HelloDev stores your draft and records the outbound visit. Code execution, submission and verdict are handled by the original judge.',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
