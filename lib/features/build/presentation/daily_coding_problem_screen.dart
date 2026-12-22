import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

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
            SizedBox(
              width: double.infinity,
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
            const SizedBox(height: 2),
            Text(
              "Today's pick from ${problem.sourceLabel}. The statement opens inside HelloDev; the official judge remains the source of truth.",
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
    extends ConsumerState<DailyProblemWorkspaceScreen>
    with SingleTickerProviderStateMixin {
  static const _languages = <String, String>{
    'Python 3': 'python',
    'C++17': 'cpp',
    'Java 17': 'java',
    'JavaScript': 'javascript',
    'Dart': 'dart',
  };

  final TextEditingController _codeController = TextEditingController();
  late final TabController _tabs;
  WebViewController? _problemController;
  String _language = 'python';
  bool _loadingDraft = true;
  bool _saving = false;
  bool _openingJudge = false;
  bool _checkingSubmission = false;
  bool _problemLoading = true;
  bool _problemLoadError = false;
  DailyProblemSubmission? _submission;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    if (!kIsWeb) {
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) {
              if (mounted) {
                setState(() {
                  _problemLoading = true;
                  _problemLoadError = false;
                });
              }
            },
            onPageFinished: (_) {
              if (mounted) setState(() => _problemLoading = false);
            },
            onWebResourceError: (_) {
              if (mounted) {
                setState(() {
                  _problemLoading = false;
                  _problemLoadError = true;
                });
              }
            },
          ),
        );
      _problemController = controller;
      unawaited(
        controller.loadRequest(Uri.parse(widget.problem.sourceUrl)),
      );
    }
    unawaited(_loadDraft());
  }

  @override
  void dispose() {
    _tabs.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _loadDraft() async {
    try {
      final repository = ref.read(buildRepositoryProvider);
      if (repository == null) return;
      final draft = await repository.fetchDailyProblemDraftRecord(
        widget.problem.id,
      );
      if (!mounted) return;
      if (draft != null) {
        _codeController.text = draft['source_code']?.toString() ?? '';
        final language = draft['language']?.toString();
        if (_languages.containsValue(language)) {
          _language = language!;
        }
      }
      final latestSubmission =
          await repository.fetchLatestDailyProblemSubmission(widget.problem.id);
      if (mounted && latestSubmission != null) {
        _submission = latestSubmission;
      }
    } catch (_) {
      // Keep the editor usable if an earlier draft cannot be loaded.
    } finally {
      if (mounted) setState(() => _loadingDraft = false);
    }
  }

  Future<bool> _saveDraft({bool showConfirmation = true}) async {
    final repository = ref.read(buildRepositoryProvider);
    if (repository == null) {
      _showMessage('Sign in to HelloDev to save this solution.');
      return false;
    }
    setState(() => _saving = true);
    try {
      await repository.saveDailyProblemDraft(
        problemId: widget.problem.id,
        language: _language,
        sourceCode: _codeController.text,
      );
      if (showConfirmation) {
        _showMessage('Solution draft saved to your HelloDev account.');
      }
      return true;
    } catch (error) {
      _showMessage(error.toString().replaceFirst('Bad state: ', ''));
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copySolution() async {
    if (_codeController.text.trim().isEmpty) {
      _showMessage('Write your solution before copying it.');
      return;
    }
    await Clipboard.setData(ClipboardData(text: _codeController.text));
    _showMessage('Solution copied. Paste it into the official Codeforces form.');
  }

  Uri _officialSubmissionUri() {
    final parts = widget.problem.sourceProblemId.split('-');
    if (parts.length == 2 && parts.first.isNotEmpty && parts.last.isNotEmpty) {
      return Uri.https(
        'codeforces.com',
        '/contest/${parts.first}/submit',
        {'submittedProblemIndex': parts.last},
      );
    }
    return Uri.parse(widget.problem.sourceUrl);
  }

  Future<void> _openOfficialSubmission() async {
    if (_codeController.text.trim().isEmpty) {
      _showMessage('Write your solution before opening the judge form.');
      return;
    }
    setState(() => _openingJudge = true);
    try {
      final saved = await _saveDraft(showConfirmation: false);
      if (!saved || !mounted) return;
      await Clipboard.setData(ClipboardData(text: _codeController.text));
      final target = _officialSubmissionUri();
      if (kIsWeb) {
        final opened = await launchUrl(
          target,
          mode: LaunchMode.platformDefault,
        );
        if (!opened) {
          _showMessage('Could not open the Codeforces submission form.');
        }
      } else {
        await _problemController!.loadRequest(target);
        if (mounted) _tabs.animateTo(0);
        _showMessage('Draft saved and copied. Paste it into the Codeforces editor.');
      }
    } catch (_) {
      _showMessage('Could not open the official Codeforces submission form.');
    } finally {
      if (mounted) setState(() => _openingJudge = false);
    }
  }

  Future<void> _openProblemStatement() async {
    if (kIsWeb) {
      final opened = await launchUrl(
        Uri.parse(widget.problem.sourceUrl),
        mode: LaunchMode.platformDefault,
      );
      if (!opened) _showMessage('Could not open the original problem.');
      return;
    }
    await _problemController!.loadRequest(Uri.parse(widget.problem.sourceUrl));
  }

  Future<void> _refreshOfficialResult() async {
    final repository = ref.read(buildRepositoryProvider);
    if (repository == null) {
      _showMessage('Sign in to HelloDev before checking your submission.');
      return;
    }
    setState(() => _checkingSubmission = true);
    try {
      final result = await repository.refreshCodeforcesSubmission(
        problemId: widget.problem.id,
      );
      if (!mounted) return;
      if (result == null) {
        setState(() => _submission = null);
        _showMessage(
          'No matching submission found in your latest 100 Codeforces submissions. Submit it, then refresh again.',
        );
      } else {
        setState(() => _submission = result);
        _showMessage('Official Codeforces result synced to HelloDev.');
      }
    } catch (error) {
      _showMessage(error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _checkingSubmission = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _buildProblemTab(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    if (kIsWeb) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.open_in_browser_rounded,
                size: 36,
                color: colors.primary,
              ),
              const SizedBox(height: 10),
              Text(
                'Open the official statement',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'The embedded judge view is available in the Android and iOS apps. Open the statement in your browser on web.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _openProblemStatement,
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('Read on Codeforces'),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        if (_problemLoading) const LinearProgressIndicator(minHeight: 2),
        if (_problemLoadError)
          Material(
            color: colors.errorContainer,
            child: ListTile(
              dense: true,
              leading: Icon(
                Icons.wifi_off_rounded,
                color: colors.onErrorContainer,
              ),
              title: Text(
                'The official statement could not be loaded.',
                style: TextStyle(color: colors.onErrorContainer),
              ),
              trailing: TextButton(
                onPressed: _openProblemStatement,
                child: const Text('Retry'),
              ),
            ),
          ),
        Expanded(child: WebViewWidget(controller: _problemController!)),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border(top: BorderSide(color: colors.outlineVariant)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Official Codeforces statement',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _openOfficialSubmission,
                icon: const Icon(Icons.send_rounded, size: 16),
                label: const Text('Submit'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSolutionTab(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Your solution',
                style: theme.textTheme.titleLarge?.copyWith(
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
        const SizedBox(height: 5),
        Text(
          'Write and save your work in HelloDev. The official judge receives your submission on Codeforces.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 11),
        Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: TextField(
            controller: _codeController,
            minLines: 16,
            maxLines: 28,
            keyboardType: TextInputType.multiline,
            autocorrect: false,
            enableSuggestions: false,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 13,
              height: 1.5,
            ),
            decoration: InputDecoration(
              hintText: _loadingDraft
                  ? 'Loading saved solution…'
                  : '// Write your solution here',
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(14),
            ),
          ),
        ),
        const SizedBox(height: 11),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _saving || _loadingDraft
                    ? null
                    : () => _saveDraft(),
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined, size: 17),
                label: Text(_saving ? 'Saving…' : 'Save in HelloDev'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _copySolution,
              icon: const Icon(Icons.copy_rounded, size: 16),
              label: const Text('Copy'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: FilledButton.tonalIcon(
            onPressed: _openingJudge ? null : _openOfficialSubmission,
            icon: _openingJudge
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.open_in_browser_rounded, size: 17),
            label: Text(
              _openingJudge
                  ? 'Preparing official judge…'
                  : 'Submit on Codeforces',
            ),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          'HelloDev saves your code first, then copies it to the clipboard and opens the official submission form inside the app. Paste it there and submit; Codeforces runs the tests.',
          style: theme.textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                'Official judge result',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _checkingSubmission ? null : _refreshOfficialResult,
              icon: _checkingSubmission
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync_rounded, size: 16),
              label: Text(_checkingSubmission ? 'Checking' : 'Refresh'),
            ),
          ],
        ),
        if (_submission == null)
          Text(
            'After submitting on Codeforces, refresh here to sync its verdict, language, execution time and memory usage.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.4,
            ),
          )
        else
          _OfficialSubmissionCard(submission: _submission!),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final problem = widget.problem;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
        appBar: AppBar(
          title: Text(
            problem.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          bottom: TabBar(
            controller: _tabs,
            tabs: const [
              Tab(icon: Icon(Icons.article_outlined), text: 'Problem'),
              Tab(icon: Icon(Icons.code_rounded), text: 'Your solution'),
            ],
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${problem.sourceLabel} · ${problem.difficultyLabel}'
                        '${problem.rating == null ? '' : ' · Rating ${problem.rating}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (problem.tags.isNotEmpty)
                      Text(
                        problem.tags.take(2).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    _buildProblemTab(context),
                    _buildSolutionTab(context),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
  }
}

class _OfficialSubmissionCard extends StatelessWidget {
  const _OfficialSubmissionCard({required this.submission});

  final DailyProblemSubmission submission;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final accepted = submission.accepted;
    final verdictColor = accepted ? Colors.green.shade700 : colors.primary;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                accepted ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                color: verdictColor,
                size: 19,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  submission.verdict.replaceAll('_', ' '),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: verdictColor,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Text(
                '@${submission.handle}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _ProblemMetaChip(label: submission.language),
              _ProblemMetaChip(label: '${submission.timeConsumedMillis} ms'),
              _ProblemMetaChip(
                label: '${(submission.memoryConsumedBytes / 1024).round()} KB',
              ),
            ],
          ),
          if (submission.submittedAt != null) ...[
            const SizedBox(height: 8),
            Text(
              'Submitted ${submission.submittedAt!.toLocal()}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'This result is read from the linked public Codeforces handle. The handle owner has not been independently verified.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}
