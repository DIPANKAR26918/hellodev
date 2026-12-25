import 'package:flutter/material.dart';

import '../../../app/layout/app_responsive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/trust_safety_providers.dart';
import '../domain/trust_safety_models.dart';
import 'moderation_queue_screen.dart';

class SafetyCenterScreen extends ConsumerStatefulWidget {
  const SafetyCenterScreen({super.key});

  @override
  ConsumerState<SafetyCenterScreen> createState() => _SafetyCenterScreenState();
}

class _SafetyCenterScreenState extends ConsumerState<SafetyCenterScreen> {
  late Future<_SafetyData> _data;
  final _keywordController = TextEditingController();
  final _appealController = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  @override
  void dispose() {
    _keywordController.dispose();
    _appealController.dispose();
    super.dispose();
  }

  Future<_SafetyData> _load() async {
    final repository = ref.read(trustSafetyRepositoryProvider);
    if (repository == null) {
      throw StateError('Safety settings are unavailable.');
    }
    final values = await Future.wait<dynamic>([
      repository.fetchBlockedAccounts(),
      repository.fetchMutedAccounts(),
      repository.fetchMutedKeywords(),
      repository.fetchCommentPermission(),
      repository.fetchMyReports(),
      repository.fetchMyRestrictions(),
      repository.fetchMyAppealStatuses(),
      repository.isModerator(),
    ]);
    return _SafetyData(
      blocked: values[0] as List<SafetyAccount>,
      muted: values[1] as List<SafetyAccount>,
      keywords: values[2] as List<String>,
      commentPermission: values[3] as String,
      reports: values[4] as List<UserContentReport>,
      restrictions: values[5] as List<ActiveAccountRestriction>,
      appeals: values[6] as List<String>,
      moderator: values[7] as bool,
    );
  }

  Future<void> _refresh() async {
    setState(() => _data = _load());
    await _data;
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(success)));
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('That safety setting could not be updated.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Safety Center')),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AppResponsive.isDesktopWeb(context) ? 1160 : 920,
          ),
          child: FutureBuilder<_SafetyData>(
            future: _data,
            builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return _message(
              context,
              'Could not load safety settings.',
              'Check your connection and try again.',
              onRetry: _refresh,
            );
          }
          final data = snapshot.data!;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 36),
              children: [
                _header(context),
                if (data.moderator) ...[
                  const SizedBox(height: 14),
                  Card(
                    child: ListTile(
                      leading: Icon(
                        Icons.admin_panel_settings_outlined,
                        color: colors.primary,
                      ),
                      title: const Text('Moderation workspace'),
                      subtitle: const Text('Review reports and appeals'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ModerationQueueScreen(),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                _section(
                  context,
                  'Comment permissions',
                  'Choose who can comment on your posts.',
                  child: DropdownButtonFormField<String>(
                    initialValue: data.commentPermission,
                    decoration: const InputDecoration(isDense: true),
                    items: const [
                      DropdownMenuItem(
                        value: 'everyone',
                        child: Text('Everyone'),
                      ),
                      DropdownMenuItem(
                        value: 'followers',
                        child: Text('People I follow'),
                      ),
                      DropdownMenuItem(value: 'nobody', child: Text('Nobody')),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) {
                            if (value != null) {
                              _run(
                                () => ref
                                    .read(trustSafetyRepositoryProvider)!
                                    .updateCommentPermission(value),
                                'Comment permissions updated.',
                              );
                            }
                          },
                  ),
                ),
                const SizedBox(height: 14),
                _section(
                  context,
                  'Muted keywords',
                  'Posts and comments containing these words are hidden from your feed.',
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _keywordController,
                              maxLength: 40,
                              decoration: const InputDecoration(
                                hintText: 'Add a word or tag',
                                counterText: '',
                                isDense: true,
                              ),
                              onSubmitted: (_) => _addKeyword(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            tooltip: 'Add keyword',
                            onPressed: _busy ? null : _addKeyword,
                            icon: const Icon(Icons.add_rounded),
                          ),
                        ],
                      ),
                      if (data.keywords.isEmpty)
                        _empty(context, 'No muted keywords yet.')
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: data.keywords
                              .map(
                                (word) => InputChip(
                                  label: Text(word),
                                  onDeleted: _busy
                                      ? null
                                      : () => _run(
                                          () => ref
                                              .read(
                                                trustSafetyRepositoryProvider,
                                              )!
                                              .removeMutedKeyword(word),
                                          'Muted keyword removed.',
                                        ),
                                ),
                              )
                              .toList(),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _accountSection(
                  context,
                  'Muted accounts',
                  'Their posts and Stories are hidden from your view. They are not notified.',
                  data.muted,
                  'Unmute',
                  (account) => _run(
                    () => ref
                        .read(trustSafetyRepositoryProvider)!
                        .unmuteAccount(account.id),
                    'Account unmuted.',
                  ),
                ),
                const SizedBox(height: 14),
                _accountSection(
                  context,
                  'Blocked accounts',
                  'Blocked accounts cannot view your posts or contact you.',
                  data.blocked,
                  'Unblock',
                  (account) => _run(
                    () => ref
                        .read(trustSafetyRepositoryProvider)!
                        .unblockAccount(account.id),
                    'Account unblocked.',
                  ),
                ),
                const SizedBox(height: 14),
                _section(
                  context,
                  'Your reports',
                  'Reports are private. You can follow their review status here.',
                  child: data.reports.isEmpty
                      ? _empty(context, 'You have not submitted any reports.')
                      : Column(
                          children: data.reports
                              .map(
                                (report) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    '${report.targetType.toUpperCase()} · ${report.reason}',
                                  ),
                                  subtitle: Text(_date(report.createdAt)),
                                  trailing: _status(context, report.status),
                                ),
                              )
                              .toList(),
                        ),
                ),
                if (data.restrictions.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _section(
                    context,
                    'Account restrictions',
                    'You can appeal an active restriction. Appeals are reviewed by the moderation team.',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final restriction in data.restrictions)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.info_outline_rounded),
                            title: Text('${restriction.scope} restriction'),
                            subtitle: Text(
                              'Reason: ${restriction.reasonCode} · Ends: ${restriction.endsAt == null ? 'No expiry' : _date(restriction.endsAt!)}',
                            ),
                          ),
                        TextField(
                          controller: _appealController,
                          minLines: 3,
                          maxLines: 5,
                          maxLength: 2000,
                          decoration: const InputDecoration(
                            labelText:
                                'Explain why this restriction should be reviewed',
                            alignLabelWithHint: true,
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton(
                            onPressed: _busy
                                ? null
                                : () => _run(
                                    () => ref
                                        .read(trustSafetyRepositoryProvider)!
                                        .submitAppeal(_appealController.text),
                                    'Appeal submitted.',
                                  ),
                            child: const Text('Submit appeal'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (data.appeals.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _section(
                    context,
                    'Appeal history',
                    'Updates appear here when the team reviews your appeal.',
                    child: Wrap(
                      spacing: 8,
                      children: data.appeals
                          .map((status) => _status(context, status))
                          .toList(),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  'HelloDev may restrict accounts that repeatedly violate community rules. Moderation decisions are recorded and can be appealed.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _addKeyword() async {
    final value = _keywordController.text.trim();
    if (value.isEmpty) return;
    await _run(
      () => ref.read(trustSafetyRepositoryProvider)!.addMutedKeyword(value),
      'Keyword muted.',
    );
    _keywordController.clear();
  }

  Widget _header(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 8, 2, 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Your space, your boundaries.',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          'Control who can reach you and what you see.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    ),
  );

  Widget _section(
    BuildContext context,
    String title,
    String subtitle, {
    required Widget child,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 13),
          child,
        ],
      ),
    );
  }

  Widget _accountSection(
    BuildContext context,
    String title,
    String subtitle,
    List<SafetyAccount> accounts,
    String action,
    ValueChanged<SafetyAccount> onAction,
  ) => _section(
    context,
    title,
    subtitle,
    child: accounts.isEmpty
        ? _empty(context, 'No accounts here.')
        : Column(
            children: accounts
                .map(
                  (account) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundImage: account.avatarUrl == null
                          ? null
                          : NetworkImage(account.avatarUrl!),
                      child: account.avatarUrl == null
                          ? Text(
                              account.displayName.isEmpty
                                  ? '?'
                                  : account.displayName[0].toUpperCase(),
                            )
                          : null,
                    ),
                    title: Text(account.displayName),
                    subtitle: Text('@${account.username}'),
                    trailing: TextButton(
                      onPressed: _busy ? null : () => onAction(account),
                      child: Text(action),
                    ),
                  ),
                )
                .toList(),
          ),
  );

  Widget _empty(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(text, style: Theme.of(context).textTheme.bodySmall),
  );

  Widget _status(BuildContext context, String status) {
    final colors = Theme.of(context).colorScheme;
    return Chip(
      label: Text(status.replaceAll('_', ' ')),
      backgroundColor: colors.surfaceContainerHighest,
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _message(
    BuildContext context,
    String title,
    String body, {
    required VoidCallback onRetry,
  }) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(body, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          FilledButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    ),
  );

  String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
}

class _SafetyData {
  const _SafetyData({
    required this.blocked,
    required this.muted,
    required this.keywords,
    required this.commentPermission,
    required this.reports,
    required this.restrictions,
    required this.appeals,
    required this.moderator,
  });

  final List<SafetyAccount> blocked;
  final List<SafetyAccount> muted;
  final List<String> keywords;
  final String commentPermission;
  final List<UserContentReport> reports;
  final List<ActiveAccountRestriction> restrictions;
  final List<String> appeals;
  final bool moderator;
}
