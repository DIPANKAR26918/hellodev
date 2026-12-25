import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/layout/app_adaptive_modal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../application/collaboration_providers.dart';
import '../domain/developer_session.dart';

Future<void> showCreateDeveloperSessionSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  await AppAdaptiveModal.show<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _CreateDeveloperSessionSheet(),
  );
  ref.invalidate(developerLiveSessionsProvider);
}

class DeveloperSessionsTab extends ConsumerStatefulWidget {
  const DeveloperSessionsTab({super.key});

  @override
  ConsumerState<DeveloperSessionsTab> createState() =>
      _DeveloperSessionsTabState();
}

class _DeveloperSessionsTabState extends ConsumerState<DeveloperSessionsTab> {
  Timer? _presenceRefreshTimer;

  @override
  void initState() {
    super.initState();
    _presenceRefreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) {
        if (mounted) ref.invalidate(developerLiveSessionsProvider);
      },
    );
  }

  @override
  void dispose() {
    _presenceRefreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sessions = ref.watch(developerLiveSessionsProvider);
    final colors = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(developerLiveSessionsProvider),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(17, 14, 17, 30),
        children: [
          _LiveStudioHero(
            onStart: () => showCreateDeveloperSessionSheet(context, ref),
          ),
          const SizedBox(height: 23),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Open workshops',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.45,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Jump into a session that is happening now.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              sessions.when(
                data: (items) => _LiveCountBadge(count: items.length),
                loading: () => const _LiveCountBadge(count: null),
                error: (error, stackTrace) => const SizedBox.shrink(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          sessions.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 38),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, stackTrace) => const _LiveStudioEmptyState(
              icon: Icons.wifi_off_rounded,
              title: 'Live rooms are unavailable',
              message: 'Check your connection and pull down to try again.',
              onStart: null,
              actionLabel: null,
            ),
            data: (items) => items.isEmpty
                ? _LiveStudioEmptyState(
                    icon: Icons.terminal_rounded,
                    title: 'The first room starts with you.',
                    message:
                        'Join a live build session or pair on a real project.',
                    onStart: () =>
                        showCreateDeveloperSessionSheet(context, ref),
                    actionLabel: 'Start the first room',
                  )
                : Column(
                    children: [
                      for (final session in items)
                        _LiveSessionTile(session: session),
                    ],
                  ),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(
              'Shared code and room chat stay in sync while the room is live.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveStudioHero extends StatelessWidget {
  const _LiveStudioHero({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(21, 20, 21, 21),
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: BorderRadius.circular(23),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: colors.onPrimary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.terminal_rounded,
                  color: colors.onPrimary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 11),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'HELLODEV WORKSHOP',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.onPrimary.withValues(alpha: 0.78),
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.15,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFF71E5B4),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'A room for real-time building',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: colors.onPrimary.withValues(alpha: 0.92),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'Build live.\nNot alone.',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: colors.onPrimary,
              fontWeight: FontWeight.w900,
              height: 1.02,
              letterSpacing: -0.85,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Pair on a tricky bug, review an idea or walk developers through your code — together in one shared room.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colors.onPrimary.withValues(alpha: 0.86),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 17),
          const Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _LiveFeatureChip(
                icon: Icons.code_rounded,
                label: 'Shared code',
              ),
              _LiveFeatureChip(
                icon: Icons.forum_outlined,
                label: 'Room chat',
              ),
              _LiveFeatureChip(
                icon: Icons.people_alt_outlined,
                label: 'Build together',
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onStart,
              icon: const Icon(Icons.rocket_launch_rounded, size: 18),
              label: const Text('Start a workshop'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(49),
                backgroundColor: colors.surface,
                foregroundColor: colors.primary,
              ),
            ),
          ),
          const SizedBox(height: 9),
          Center(
            child: Text(
              'Choose pair programming or a live coding walkthrough.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.onPrimary.withValues(alpha: 0.72),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveFeatureChip extends StatelessWidget {
  const _LiveFeatureChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final onPrimary = Theme.of(context).colorScheme.onPrimary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: onPrimary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: onPrimary.withValues(alpha: 0.15)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: onPrimary),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: onPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveCountBadge extends StatelessWidget {
  const _LiveCountBadge({required this.count});

  final int? count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: colors.errorContainer.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 7, color: colors.error),
          const SizedBox(width: 6),
          Text(
            count == null ? 'LIVE' : '$count LIVE',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.onErrorContainer,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.35,
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveSessionTile extends ConsumerWidget {
  const _LiveSessionTile({required this.session});

  final DeveloperSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isPair = session.isPairProgramming;
    final viewerCount = session.liveViewerCount;
    final isHostedByYou =
        ref.watch(collaborationRepositoryProvider)?.currentUserId == session.hostId;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () async {
          await context.push(AppRoutes.codingSessionPath(session.id));
          if (context.mounted) ref.invalidate(developerLiveSessionsProvider);
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(
                          isPair
                              ? Icons.people_alt_outlined
                              : Icons.cast_for_education_outlined,
                          color: colors.primary,
                          size: 18,
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            isPair ? 'PAIR PROGRAMMING' : 'LIVE CODING',
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.55,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const _LiveCountBadge(count: null),
                ],
              ),
              const SizedBox(height: 11),
              Text(
                session.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.2,
                ),
              ),
              if (session.description.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  session.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 13),
              Row(
                children: [
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: colors.primaryContainer,
                    backgroundImage: session.hostAvatarUrl == null
                        ? null
                        : NetworkImage(session.hostAvatarUrl!),
                    child: session.hostAvatarUrl == null
                        ? Icon(
                            Icons.person_rounded,
                            size: 15,
                            color: colors.onPrimaryContainer,
                          )
                        : null,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.hostDisplayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '@${session.hostUsername}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        if (isHostedByYou) ...[
                          const SizedBox(height: 4),
                          const _HostedByYouBadge(),
                        ],
                      ],
                    ),
                  ),
                  _SessionMetaChip(
                    icon: Icons.code_rounded,
                    label: session.programmingLanguage,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Divider(color: colors.outlineVariant, height: 1),
              const SizedBox(height: 11),
              Row(
                children: [
                  Icon(
                    Icons.visibility_outlined,
                    size: 17,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '$viewerCount watching',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () async {
                      await context.push(AppRoutes.codingSessionPath(session.id));
                      if (context.mounted) {
                        ref.invalidate(developerLiveSessionsProvider);
                      }
                    },
                    icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                    label: const Text('Join room'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}


class _HostedByYouBadge extends StatelessWidget {
  const _HostedByYouBadge();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: .72),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.person_pin_circle_outlined, size: 12, color: colors.primary),
          const SizedBox(width: 4),
          Text(
            'Hosted by you',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontSize: 10,
              color: colors.primary,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionMetaChip extends StatelessWidget {
  const _SessionMetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: colors.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveStudioEmptyState extends StatelessWidget {
  const _LiveStudioEmptyState({
    required this.icon,
    required this.title,
    required this.message,
    required this.onStart,
    required this.actionLabel,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onStart;
  final String? actionLabel;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(17),
            ),
            child: Icon(icon, color: colors.primary, size: 27),
          ),
          const SizedBox(height: 13),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          if (onStart != null && actionLabel != null) ...[
            const SizedBox(height: 15),
            FilledButton.icon(
              onPressed: onStart,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(actionLabel!),
            ),
          ],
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
  String _topic = 'General';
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
        topic: _topic,
      );
      ref.invalidate(developerLiveSessionsProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      context.push(AppRoutes.codingSessionPath(sessionId));
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Bad state: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message.isEmpty
                ? 'Could not create this workshop.'
                : message,
          ),
        ),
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
              Text('Start a workshop', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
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
              const SizedBox(height: 9),
              DropdownButtonFormField<String>(
                initialValue: _topic,
                decoration: const InputDecoration(labelText: 'Session topic'),
                items: const [
                  'General',
                  'Web development',
                  'Mobile development',
                  'AI / ML',
                  'Data structures',
                  'Open source',
                  'Backend',
                  'DevOps',
                  'UI / UX',
                ].map((topic) => DropdownMenuItem(
                  value: topic,
                  child: Text(topic),
                )).toList(),
                onChanged: _saving ? null : (value) {
                  if (value != null) setState(() => _topic = value);
                },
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
