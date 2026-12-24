import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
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
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Daily coding problem',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 9),
        problems.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
          error: (error, stackTrace) => _DailyProblemNotice(
            icon: Icons.sync_problem_rounded,
            message: 'Problem feed unavailable.',
            actionLabel: 'Retry',
            onAction: () => ref.invalidate(dailyCodingProblemsProvider),
          ),
          data: (items) {
            if (items.isEmpty) {
              return const _DailyProblemNotice(
                icon: Icons.calendar_today_outlined,
                message: "Today's problem hasn't synced yet.",
              );
            }
            return Column(
              children: items.take(8).map(
                (problem) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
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

    final details = <String>[
      problem.difficultyLabel,
      if (problem.rating != null) 'Rating ${problem.rating}',
      '${problem.solvedCount} solved',
    ].join('  ·  ');

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => DailyProblemWorkspaceScreen(problem: problem),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    problem.sourceLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    details,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                problem.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (problem.tags.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  problem.tags.take(3).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DailyProblemWorkspaceScreen(problem: problem),
                    ),
                  ),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.code_rounded, size: 16),
                  label: const Text('Solve'),
                ),
              ),
            ],
          ),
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
  String _language = 'python';
  bool _loadingDraft = true;
  bool _saving = false;
  bool _openingJudge = false;
  bool _checkingSubmission = false;
  bool _problemWebViewLoading = true;
  bool _problemWebViewFailed = false;
  WebViewController? _problemWebController;
  DailyProblemSubmission? _submission;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _configureOfficialProblemView();
    unawaited(_loadDraft());
  }

  @override
  void dispose() {
    _tabs.dispose();
    _codeController.dispose();
    super.dispose();
  }


  bool _isTrustedProblemHost(String host) {
    final normalizedHost = host.toLowerCase();
    final allowedHosts = switch (widget.problem.source.toLowerCase()) {
      'codeforces' => const {'codeforces.com', 'www.codeforces.com'},
      'codechef' => const {'codechef.com', 'www.codechef.com'},
      'geeksforgeeks' => const {'geeksforgeeks.org', 'www.geeksforgeeks.org'},
      'leetcode' => const {'leetcode.com', 'www.leetcode.com'},
      _ => const <String>{},
    };
    return allowedHosts.contains(normalizedHost);
  }

  Uri? _trustedProblemUri() {
    final uri = Uri.tryParse(widget.problem.sourceUrl);
    if (uri == null || uri.scheme != 'https' || uri.userInfo.isNotEmpty) {
      return null;
    }
    return _isTrustedProblemHost(uri.host) ? uri : null;
  }

  void _configureOfficialProblemView() {
    // The mobile app displays the provider's real statement page rather than
    // flattening its HTML into plain text. This preserves MathJax, diagrams,
    // lists, tables, sample blocks and the source site's spacing/typography.
    // Web builds keep the existing native statement fallback because
    // webview_flutter does not provide a web implementation.
    if (kIsWeb) return;
    final uri = _trustedProblemUri();
    if (uri == null) return;

    _problemWebController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) {
              setState(() {
                _problemWebViewLoading = true;
                _problemWebViewFailed = false;
              });
            }
          },
          onPageFinished: (_) {
            if (mounted) {
              setState(() {
                _problemWebViewLoading = false;
                _problemWebViewFailed = false;
              });
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() {
                _problemWebViewLoading = false;
                _problemWebViewFailed = true;
              });
            }
          },
          onNavigationRequest: (request) {
            final target = Uri.tryParse(request.url);
            final trusted = target != null &&
                target.scheme == 'https' &&
                _isTrustedProblemHost(target.host);
            if (trusted) return NavigationDecision.navigate;
            if (target != null) {
              unawaited(
                launchUrl(target, mode: LaunchMode.externalApplication),
              );
            }
            return NavigationDecision.prevent;
          },
        ),
      )
      ..loadRequest(uri);
  }

  Widget _buildOfficialProblemView() {
    final controller = _problemWebController;
    if (controller == null) return const SizedBox.shrink();

    return Stack(
      fit: StackFit.expand,
      children: [
        WebViewWidget(controller: controller),
        if (_problemWebViewLoading)
          const Align(
            alignment: Alignment.topCenter,
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if (_problemWebViewFailed)
          Positioned.fill(
            child: ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.wifi_off_rounded,
                        size: 36,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'The original problem could not be loaded.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Check your connection and try again. The source page remains available on the official website.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              height: 1.45,
                            ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: () {
                          setState(() {
                            _problemWebViewFailed = false;
                            _problemWebViewLoading = true;
                          });
                          unawaited(controller.reload());
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Retry'),
                      ),
                      TextButton(
                        onPressed: _openProblemStatement,
                        child: const Text('Open in browser'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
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
      final opened = await launchUrl(
        _officialSubmissionUri(),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        _showMessage('Could not open the Codeforces submission form.');
      } else {
        _showMessage(
          'Draft saved and copied. Paste it into the official Codeforces editor.',
        );
      }
    } catch (_) {
      _showMessage('Could not open the official Codeforces submission form.');
    } finally {
      if (mounted) setState(() => _openingJudge = false);
    }
  }

  Future<void> _openProblemStatement() async {
    final opened = await launchUrl(
      Uri.parse(widget.problem.sourceUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) _showMessage('Could not open the original problem.');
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
    if (_problemWebController != null) {
      return _buildOfficialProblemView();
    }

    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final statement = ref.watch(
      dailyProblemStatementProvider(widget.problem.id),
    );

    return Column(
      children: [
        Expanded(
          child: statement.when(
            loading: () => const Center(
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            error: (error, stackTrace) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.article_outlined,
                      size: 38,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Problem statement unavailable',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'HelloDev could not load the statement right now. Try again or open the original problem.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      children: [
                        FilledButton(
                          onPressed: () => ref.invalidate(
                            dailyProblemStatementProvider(widget.problem.id),
                          ),
                          child: const Text('Try again'),
                        ),
                        TextButton(
                          onPressed: _openProblemStatement,
                          child: const Text('Open original'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            data: (content) => ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                Text(
                  content.name.isEmpty ? widget.problem.name : content.name,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                    letterSpacing: -.35,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (content.timeLimit.isNotEmpty)
                      _ProblemMetaChip(label: 'Time: ${content.timeLimit}'),
                    if (content.memoryLimit.isNotEmpty)
                      _ProblemMetaChip(label: 'Memory: ${content.memoryLimit}'),
                  ],
                ),
                const SizedBox(height: 18),
                _DailyStatementSection(
                  title: 'Problem',
                  body: content.statement,
                ),
                if (content.input.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  _DailyStatementSection(
                    title: 'Input',
                    body: content.input,
                  ),
                ],
                if (content.output.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  _DailyStatementSection(
                    title: 'Output',
                    body: content.output,
                  ),
                ],
                if (content.samples.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    'Examples',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (var index = 0; index < content.samples.length; index++) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Example ${index + 1} · Input',
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 7),
                          SelectableText(
                            content.samples[index].input,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 13,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 13),
                          Text(
                            'Output',
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 7),
                          SelectableText(
                            content.samples[index].output,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 13,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
                if (content.note.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _DailyStatementSection(
                    title: 'Note',
                    body: content.note,
                  ),
                ],
                const SizedBox(height: 16),
                TextButton.icon(
                  onPressed: _openProblemStatement,
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: const Text('Open original on Codeforces'),
                ),
              ],
            ),
          ),
        ),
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
                  'Codeforces problem statement',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _openingJudge ? null : _openOfficialSubmission,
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


class _DailyStatementSection extends StatelessWidget {
  const _DailyStatementSection({
    required this.title,
    required this.body,
  });

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 7),
        SelectableText(
          body,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurface,
            height: 1.58,
          ),
        ),
      ],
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
