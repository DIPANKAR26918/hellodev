import 'package:flutter/material.dart';

import '../../../app/layout/app_responsive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/layout/app_adaptive_modal.dart';
import '../application/trust_safety_providers.dart';
import '../domain/trust_safety_models.dart';

class ModerationQueueScreen extends ConsumerStatefulWidget {
  const ModerationQueueScreen({super.key});

  @override
  ConsumerState<ModerationQueueScreen> createState() =>
      _ModerationQueueScreenState();
}

class _ModerationQueueScreenState extends ConsumerState<ModerationQueueScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late Future<_ModerationData> _data;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _data = _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<_ModerationData> _load() async {
    final repository = ref.read(trustSafetyRepositoryProvider);
    if (repository == null) throw StateError('Moderation is unavailable.');
    final values = await Future.wait<dynamic>([
      repository.fetchModerationQueue(),
      repository.fetchModerationAppeals(),
    ]);
    return _ModerationData(
      reports: values[0] as List<ModerationQueueReport>,
      appeals: values[1] as List<ModerationAppeal>,
    );
  }

  Future<void> _refresh() async {
    setState(() => _data = _load());
    await _data;
  }

  Future<void> _reviewReport(ModerationQueueReport report) async {
    final decision = await AppAdaptiveModal.show<_ReportDecision>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _ReportDecisionSheet(report: report),
    );
    if (decision == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(trustSafetyRepositoryProvider)!
          .reviewReport(
            reportId: report.id,
            action: decision.action,
            note: decision.note,
            durationHours: decision.durationHours,
          );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Report review saved.')));
      }
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not complete this moderation action.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reviewAppeal(ModerationAppeal appeal, String decision) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          decision == 'accepted' ? 'Accept appeal?' : 'Reject appeal?',
        ),
        content: TextField(
          controller: controller,
          maxLength: 1000,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Review note (optional)',
            alignLabelWithHint: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      controller.dispose();
      return;
    }

    setState(() => _busy = true);
    try {
      await ref
          .read(trustSafetyRepositoryProvider)!
          .reviewAppeal(
            appealId: appeal.id,
            decision: decision,
            note: controller.text,
          );
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not review this appeal.')),
        );
      }
    } finally {
      controller.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Moderation'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Reports'),
            Tab(text: 'Appeals'),
          ],
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AppResponsive.isDesktopWeb(context) ? 1240 : 960,
          ),
          child: FutureBuilder<_ModerationData>(
            future: _data,
            builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Moderator access could not be verified.'),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _refresh,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }

          final data = snapshot.data!;
          return TabBarView(
            controller: _tabs,
            children: [_reportList(data.reports), _appealList(data.appeals)],
          );
            },
          ),
        ),
      ),
    );
  }

  Widget _reportList(List<ModerationQueueReport> reports) {
    if (reports.isEmpty) return _empty('No open reports.');
    return RefreshIndicator(
      onRefresh: _refresh,
      child: AppResponsive.isDesktopWeb(context)
          ? GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 560,
                mainAxisExtent: 250,
                crossAxisSpacing: 13,
                mainAxisSpacing: 13,
              ),
              itemCount: reports.length,
              itemBuilder: (context, index) => _reportCard(reports[index]),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: reports.length,
              separatorBuilder: (_, _) => const SizedBox(height: 7),
              itemBuilder: (context, index) => _reportCard(reports[index]),
            ),
    );
  }

  Widget _reportCard(ModerationQueueReport report) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _priority(report.priority),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    report.targetType.toUpperCase(),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text('${report.reportCount} report(s)'),
              ],
            ),
            const SizedBox(height: 9),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      report.preview.isEmpty
                          ? 'Content unavailable or already removed.'
                          : report.preview,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${report.reason} · ${_date(report.createdAt)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (report.details.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text('Reporter details: ${report.details}'),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonal(
                onPressed: _busy ? null : () => _reviewReport(report),
                child: const Text('Review report'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _appealList(List<ModerationAppeal> appeals) {
    if (appeals.isEmpty) return _empty('No open appeals.');
    return RefreshIndicator(
      onRefresh: _refresh,
      child: AppResponsive.isDesktopWeb(context)
          ? GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 560,
                mainAxisExtent: 210,
                crossAxisSpacing: 13,
                mainAxisSpacing: 13,
              ),
              itemCount: appeals.length,
              itemBuilder: (context, index) => _appealCard(appeals[index]),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: appeals.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) => _appealCard(appeals[index]),
            ),
    );
  }

  Widget _appealCard(ModerationAppeal appeal) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Appeal · ${appeal.restrictionScope}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(child: Text(appeal.reason)),
            ),
            const SizedBox(height: 6),
            Text(
              _date(appeal.createdAt),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 9),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed:
                      _busy ? null : () => _reviewAppeal(appeal, 'rejected'),
                  child: const Text('Reject'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed:
                      _busy ? null : () => _reviewAppeal(appeal, 'accepted'),
                  child: const Text('Accept and lift restriction'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _priority(int value) {
    final colors = Theme.of(context).colorScheme;
    final label = switch (value) {
      3 => 'Urgent',
      2 => 'Elevated',
      _ => 'Normal',
    };
    return Chip(
      label: Text(label),
      visualDensity: VisualDensity.compact,
      backgroundColor: value == 3
          ? colors.errorContainer
          : colors.surfaceContainerHighest,
    );
  }

  Widget _empty(String message) => Center(
    child: RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        children: [
          const SizedBox(height: 180),
          Icon(
            Icons.verified_user_outlined,
            size: 42,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 12),
          Center(child: Text(message)),
        ],
      ),
    ),
  );

  String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
}

class _ReportDecision {
  const _ReportDecision(this.action, this.note, this.durationHours);

  final String action;
  final String note;
  final int durationHours;
}

class _ReportDecisionSheet extends StatefulWidget {
  const _ReportDecisionSheet({required this.report});

  final ModerationQueueReport report;

  @override
  State<_ReportDecisionSheet> createState() => _ReportDecisionSheetState();
}

class _ReportDecisionSheetState extends State<_ReportDecisionSheet> {
  String _action = 'dismiss';
  int _durationHours = 24;
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final targetHasAccount = widget.report.targetAuthorId != null;
    final options = <(String, String)>[
      ('dismiss', 'Dismiss report'),
      ('remove_content', 'Hide reported content'),
      if (targetHasAccount) ...[
        ('restrict_posting', 'Restrict posting'),
        ('restrict_commenting', 'Restrict commenting'),
        ('restrict_messaging', 'Restrict messaging'),
        ('suspend_account', 'Suspend account'),
      ],
    ];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          18,
          18,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Review report',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _action,
                decoration: const InputDecoration(labelText: 'Action'),
                items: options
                    .map(
                      (item) => DropdownMenuItem(
                        value: item.$1,
                        child: Text(item.$2),
                      ),
                    )
                    .toList(),
                onChanged: (value) =>
                    setState(() => _action = value ?? 'dismiss'),
              ),
              if (_action != 'dismiss' && _action != 'remove_content') ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: _durationHours,
                  decoration: const InputDecoration(
                    labelText: 'Restriction duration',
                  ),
                  items: const [
                    DropdownMenuItem(value: 24, child: Text('24 hours')),
                    DropdownMenuItem(value: 72, child: Text('3 days')),
                    DropdownMenuItem(value: 168, child: Text('7 days')),
                    DropdownMenuItem(value: 720, child: Text('30 days')),
                  ],
                  onChanged: (value) =>
                      setState(() => _durationHours = value ?? 24),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _noteController,
                maxLength: 1000,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Internal review note',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(
                    context,
                    _ReportDecision(
                      _action,
                      _noteController.text,
                      _durationHours,
                    ),
                  ),
                  child: const Text('Confirm decision'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModerationData {
  const _ModerationData({required this.reports, required this.appeals});

  final List<ModerationQueueReport> reports;
  final List<ModerationAppeal> appeals;
}
