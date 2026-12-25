import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/layout/app_responsive.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../application/collaboration_providers.dart';
import '../domain/developer_session.dart';
import 'developer_sessions_tab.dart';

const _liveTopics = <String>[
  'All',
  'Web development',
  'Mobile development',
  'AI / ML',
  'Data structures',
  'Open source',
  'Backend',
  'DevOps',
  'UI / UX',
  'General',
];

class LiveStudioScreen extends ConsumerStatefulWidget {
  const LiveStudioScreen({super.key});

  @override
  ConsumerState<LiveStudioScreen> createState() => _LiveStudioScreenState();
}

class _LiveStudioScreenState extends ConsumerState<LiveStudioScreen> {
  String _selectedTopic = 'All';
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
    final theme = Theme.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: AppResponsive.isDesktopWeb(context) ? 1240 : 900),
        child: RefreshIndicator(
          onRefresh: () async => ref.invalidate(developerLiveSessionsProvider),
          child: sessions.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stackTrace) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(22, 34, 22, 30),
              children: [
                Text('Workshop', style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.7,
                )),
                const SizedBox(height: 18),
                _LiveMessage(
                  title: 'Live rooms could not load',
                  message: 'Check your connection, then pull down to try again.',
                  action: TextButton.icon(
                    onPressed: () => ref.invalidate(developerLiveSessionsProvider),
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: const Text('Retry'),
                  ),
                ),
              ],
            ),
            data: (allSessions) {
              final sessionsForTopic = _selectedTopic == 'All'
                  ? allSessions
                  : allSessions.where((session) => session.topic == _selectedTopic).toList();
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 17, 20, 32),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'WORKSHOP',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.45,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Build together, live.',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.75,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              'Join a real coding room, discuss the work and pair with its host.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (allSessions.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(left: 10, top: 3),
                          child: IconButton.filledTonal(
                            tooltip: 'Start a workshop',
                            onPressed: () => showCreateDeveloperSessionSheet(context, ref),
                            icon: const Icon(Icons.add_rounded, size: 22),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 21),
                  if (allSessions.isEmpty)
                    _NoLiveSessions(
                      onCreate: () => showCreateDeveloperSessionSheet(context, ref),
                    )
                  else ...[
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: colors.error,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Live workshops',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${allSessions.length} live',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 38,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _liveTopics.length,
                        separatorBuilder: (_, index) => const SizedBox(width: 7),
                        itemBuilder: (context, index) {
                          final topic = _liveTopics[index];
                          final selected = topic == _selectedTopic;
                          return ChoiceChip(
                            label: Text(topic),
                            selected: selected,
                            showCheckmark: false,
                            onSelected: (_) => setState(() => _selectedTopic = topic),
                            labelStyle: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: selected ? colors.onPrimary : colors.onSurfaceVariant,
                            ),
                            backgroundColor: colors.surface,
                            selectedColor: colors.primary,
                            side: BorderSide(
                              color: selected ? colors.primary : colors.outlineVariant,
                            ),
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 15),
                    if (sessionsForTopic.isEmpty)
                      _LiveMessage(
                        title: 'No ${_selectedTopic.toLowerCase()} rooms right now',
                        message: 'Choose another topic or start a room and bring developers together.',
                        action: TextButton(
                          onPressed: () => setState(() => _selectedTopic = 'All'),
                          child: const Text('Show all live rooms'),
                        ),
                      )
                    else if (AppResponsive.isDesktopWeb(context))
                      Wrap(
                        spacing: 13,
                        runSpacing: 13,
                        children: [
                          for (final session in sessionsForTopic)
                            SizedBox(
                              width: 430,
                              child: _LiveRoomCard(session: session),
                            ),
                        ],
                      )
                    else
                      for (final session in sessionsForTopic)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _LiveRoomCard(session: session),
                        ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    'A room includes shared code and discussion. Video and desktop sharing are available through its meeting link.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _NoLiveSessions extends StatelessWidget {
  const _NoLiveSessions({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 4),
      child: Column(
        children: [
          const _EmptySignalArtwork(size: 82),
          const SizedBox(height: 20),
          Text(
            'No one is live right now.',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 7),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Text(
              'Start the first room. Share your code, invite a developer and work through a problem together.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.sensors_rounded, size: 18),
            label: const Text('Start a workshop'),
          ),
        ],
      ),
    );
  }
}

class _EmptySignalArtwork extends StatelessWidget {
  const _EmptySignalArtwork({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return CustomPaint(
      size: Size.square(size),
      painter: _SignalPainter(color),
    );
  }
}

class _SignalPainter extends CustomPainter {
  const _SignalPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.75);
    for (final radius in [13.0, 23.0, 34.0]) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -0.95,
        1.9,
        false,
        paint,
      );
    }
    final core = Paint()..color = color;
    canvas.drawCircle(center, 5, core);
    final nodePaint = Paint()..color = color.withValues(alpha: 0.4);
    canvas.drawCircle(Offset(size.width * .18, size.height * .5), 3, nodePaint);
    canvas.drawCircle(Offset(size.width * .82, size.height * .5), 3, nodePaint);
  }

  @override
  bool shouldRepaint(covariant _SignalPainter oldDelegate) => oldDelegate.color != color;
}

class _LiveRoomCard extends ConsumerWidget {
  const _LiveRoomCard({required this.session});

  final DeveloperSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final viewers = session.activeParticipants
        .where((participant) => participant.role != 'host')
        .toList(growable: false);
    final isHostedByYou =
        ref.watch(collaborationRepositoryProvider)?.currentUserId == session.hostId;
    return Material(
      color: colors.surface,
      child: InkWell(
        onTap: () async {
          await context.push(AppRoutes.codingSessionPath(session.id));
          if (context.mounted) ref.invalidate(developerLiveSessionsProvider);
        },
        child: Container(
          padding: const EdgeInsets.fromLTRB(15, 14, 15, 13),
          decoration: BoxDecoration(
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(15),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _LiveStatusDot(color: colors.error),
                  const SizedBox(width: 7),
                  Text(
                    session.isPairProgramming ? 'PAIR PROGRAMMING' : 'LIVE CODING',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.error,
                      fontWeight: FontWeight.w900,
                      letterSpacing: .65,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    session.topic,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                session.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -.2,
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
                  _DeveloperAvatar(
                    name: session.hostDisplayName,
                    imageUrl: session.hostAvatarUrl,
                    radius: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${session.hostDisplayName}  @${session.hostUsername}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (isHostedByYou) ...[
                          const SizedBox(height: 4),
                          const _HostedByYouBadge(),
                        ],
                      ],
                    ),
                  ),
                  _ParticipantFaces(participants: viewers),
                ],
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: colors.outlineVariant),
              const SizedBox(height: 9),
              Row(
                children: [
                  Icon(Icons.code_rounded, size: 15, color: colors.onSurfaceVariant),
                  const SizedBox(width: 5),
                  Text(
                    session.programmingLanguage,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Icon(Icons.visibility_outlined, size: 15, color: colors.onSurfaceVariant),
                  const SizedBox(width: 5),
                  Text(
                    '${viewers.length} watching',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Enter room',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Icon(Icons.arrow_forward_rounded, size: 16, color: colors.primary),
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

class _ParticipantFaces extends StatelessWidget {
  const _ParticipantFaces({required this.participants});

  final List<DeveloperSessionParticipant> participants;

  @override
  Widget build(BuildContext context) {
    final visible = participants.take(4).toList(growable: false);
    if (visible.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      width: 20.0 + (visible.length - 1) * 18.0,
      height: 30,
      child: Stack(
        children: [
          for (var index = 0; index < visible.length; index++)
            Positioned(
              left: index * 18.0,
              child: _DeveloperAvatar(
                name: visible[index].displayName,
                imageUrl: visible[index].avatarUrl,
                radius: 12,
              ),
            ),
        ],
      ),
    );
  }
}

class _DeveloperAvatar extends StatelessWidget {
  const _DeveloperAvatar({
    required this.name,
    required this.imageUrl,
    required this.radius,
  });

  final String name;
  final String? imageUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final initial = name.trim().isEmpty ? 'D' : name.trim()[0].toUpperCase();
    return CircleAvatar(
      radius: radius,
      backgroundColor: colors.surfaceContainerHighest,
      backgroundImage: imageUrl == null || imageUrl!.isEmpty
          ? null
          : NetworkImage(imageUrl!),
      child: imageUrl == null || imageUrl!.isEmpty
          ? Text(
              initial,
              style: TextStyle(
                fontSize: radius * .78,
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w900,
              ),
            )
          : null,
    );
  }
}

class _LiveStatusDot extends StatelessWidget {
  const _LiveStatusDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 7,
    height: 7,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class _LiveMessage extends StatelessWidget {
  const _LiveMessage({
    required this.title,
    required this.message,
    this.action,
  });

  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w900,
          )),
          const SizedBox(height: 5),
          Text(message, style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
            height: 1.45,
          )),
          ?action,
        ],
      ),
    );
  }
}
