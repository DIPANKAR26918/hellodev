import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../application/collaboration_providers.dart';
import '../domain/developer_session.dart';

Future<void> showCreateDeveloperSessionSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _CreateDeveloperSessionSheet(),
  );
  ref.invalidate(developerLiveSessionsProvider);
}

class LiveStudioHomeSection extends ConsumerWidget {
  const LiveStudioHomeSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(developerLiveSessionsProvider);
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    Icons.sensors_rounded,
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
                        'LIVE STUDIO',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.05,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Code together, in real time.',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
                  ),
                ),
                sessions.maybeWhen(
                  data: (items) => items.isEmpty
                      ? const SizedBox.shrink()
                      : _LiveCountBadge(count: items.length),
                  orElse: () => const SizedBox.shrink(),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Text(
              'Pair up on a bug, build side by side or host a live coding walkthrough.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 11),
            sessions.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
              error: (error, stackTrace) => Text(
                'Live rooms are temporarily unavailable.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              data: (items) => items.isEmpty
                  ? Text(
                      'No rooms live right now. Be the first to open one.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  : Column(
                      children: [
                        for (final session in items.take(2))
                          _HomeLiveRoomRow(session: session),
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () =>
                      showCreateDeveloperSessionSheet(context, ref),
                  icon: const Icon(Icons.video_camera_front_outlined, size: 18),
                  label: const Text('Start a live room'),
                ),
                TextButton.icon(
                  onPressed: () => context.go(AppRoutes.liveStudioPath),
                  icon: const Icon(Icons.explore_outlined, size: 17),
                  label: const Text('Explore rooms'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeLiveRoomRow extends StatelessWidget {
  const _HomeLiveRoomRow({required this.session});

  final DeveloperSession session;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => context.push(AppRoutes.codingSessionPath(session.id)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: colors.error,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${session.programmingLanguage} · ${session.participantCount} joined',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 7),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 17,
                  color: colors.primary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LiveCountBadge extends StatelessWidget {
  const _LiveCountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Text(
          '$count LIVE',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colors.onPrimaryContainer,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.35,
          ),
        ),
      ),
    );
  }
}

class DeveloperSessionsTab extends ConsumerWidget {
  const DeveloperSessionsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(developerLiveSessionsProvider);
    final colors = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(developerLiveSessionsProvider),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(17, 14, 17, 26),
        children: [
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: 0.48),
              borderRadius: BorderRadius.circular(17),
            ),
            child: Row(
              children: [
                Icon(Icons.code_rounded, size: 28, color: colors.primary),
                const SizedBox(width: 11),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Live Studio'),
                      SizedBox(height: 3),
                      Text(
                        'Pair on a problem or host a live coding walkthrough with shared code and discussion.',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => showCreateDeveloperSessionSheet(context, ref),
            icon: const Icon(Icons.video_camera_front_outlined),
            label: const Text('Start a live room'),
          ),
          const SizedBox(height: 18),
          Text(
            'Live rooms',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          sessions.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, stackTrace) => const _SessionEmptyState(
              title: 'Live rooms could not load',
              message: 'Check your connection and try again.',
            ),
            data: (items) => items.isEmpty
                ? const _SessionEmptyState(
                    title: 'Your room can be the first one.',
                    message: 'Start a pair-programming room or host a live coding walkthrough.',
                  )
                : Column(
                    children: [
                      for (final session in items)
                        _LiveSessionTile(session: session),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _LiveSessionTile extends StatelessWidget {
  const _LiveSessionTile({required this.session});

  final DeveloperSession session;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isPair = session.isPairProgramming;
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push(AppRoutes.codingSessionPath(session.id)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  isPair ? Icons.people_alt_outlined : Icons.cast_for_education_outlined,
                  color: colors.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${isPair ? 'Pair programming' : 'Live coding'} · ${session.programmingLanguage} · ${session.participantCount} joined',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (session.description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        session.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 7),
              Icon(Icons.arrow_forward_ios_rounded, size: 15, color: colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _SessionEmptyState extends StatelessWidget {
  const _SessionEmptyState({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 16),
      child: Column(
        children: [
          Icon(Icons.code_off_rounded, size: 34, color: colors.onSurfaceVariant),
          const SizedBox(height: 11),
          Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _CreateDeveloperSessionSheet extends ConsumerStatefulWidget {
  const _CreateDeveloperSessionSheet();

  @override
  ConsumerState<_CreateDeveloperSessionSheet> createState() =>
      _CreateDeveloperSessionSheetState();
}

class _CreateDeveloperSessionSheetState
    extends ConsumerState<_CreateDeveloperSessionSheet> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _language = TextEditingController(text: 'Dart');
  String _kind = 'pair_programming';
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _language.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!(_formKey.currentState?.validate() ?? false) || _saving) return;
    final repository = ref.read(collaborationRepositoryProvider);
    if (repository == null) return;
    setState(() => _saving = true);
    try {
      final sessionId = await repository.createSession(
        title: _title.text,
        description: _description.text,
        sessionKind: _kind,
        programmingLanguage: _language.text.trim(),
      );
      ref.invalidate(developerLiveSessionsProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      context.push(AppRoutes.codingSessionPath(sessionId));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not start this coding session.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 22),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Start your Live Studio room', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 14),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'pair_programming',
                    label: Text('Pair programming'),
                    icon: Icon(Icons.people_alt_outlined),
                  ),
                  ButtonSegment(
                    value: 'live_coding',
                    label: Text('Live coding'),
                    icon: Icon(Icons.cast_for_education_outlined),
                  ),
                ],
                selected: {_kind},
                onSelectionChanged: _saving ? null : (value) => setState(() => _kind = value.first),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _title,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Room title'),
                validator: (value) => (value?.trim().length ?? 0) < 5 ? 'Use at least 5 characters.' : null,
              ),
              const SizedBox(height: 9),
              TextFormField(
                controller: _description,
                maxLength: 1600,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'What will you work on?', alignLabelWithHint: true),
              ),
              const SizedBox(height: 9),
              TextFormField(
                controller: _language,
                maxLength: 40,
                decoration: const InputDecoration(labelText: 'Programming language'),
                validator: (value) => (value?.trim().isEmpty ?? true) ? 'Add a language.' : null,
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _saving ? null : _create,
                child: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Go live'),
              ),
              const SizedBox(height: 7),
              Text(
                'The room starts immediately. Anyone can join while it is live.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
