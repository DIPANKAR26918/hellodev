import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../application/developer_platform_providers.dart';
import '../domain/developer_platform.dart';

class DeveloperRankSection extends ConsumerWidget {
  const DeveloperRankSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rank = ref.watch(developerRankSnapshotProvider);
    final accounts = ref.watch(developerPlatformAccountsProvider);
    final contributionEvents = ref.watch(developerContributionEventsProvider);
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Developer standing',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -.35,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Your work here, recognised across the developer community.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox.shrink(),
            ],
          ),
          const SizedBox(height: 15),
          rank.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: LinearProgressIndicator(minHeight: 2),
            ),
            error: (error, stackTrace) => _RankLoadError(
              onRetry: () => ref.invalidate(developerRankSnapshotProvider),
            ),
            data: (snapshot) {
              final tier = DeveloperRankTier.fromPoints(snapshot.totalPoints);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _RankEmblem(
                        tier: tier,
                        size: 72,
                      ),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tier.title,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w900,
                                letterSpacing: -.55,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              tier.description,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Row(
                              children: [
                                Text(
                                  '${snapshot.totalPoints} XP',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    color: colors.primary,
                                  ),
                                ),
                                const SizedBox(width: 9),
                                if (tier != DeveloperRankTier.legend)
                                  Text(
                                    '${tier.remainingFor(snapshot.totalPoints)} to next rank',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  )
                                else
                                  Text(
                                    'Highest rank',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: tier.progressFor(snapshot.totalPoints),
                      minHeight: 5,
                      backgroundColor: colors.surfaceContainerHighest,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _RankTierTrail(points: snapshot.totalPoints),
                  const SizedBox(height: 17),
                  Wrap(
                    spacing: 0,
                    runSpacing: 12,
                    children: [
                      _RankMetric(value: snapshot.acceptedSolutions, label: 'Accepted solutions'),
                      _RankMetric(value: snapshot.questionsAsked, label: 'Questions asked'),
                      _RankMetric(value: snapshot.solutionsShared, label: 'Solutions shared'),
                      _RankMetric(value: snapshot.projectsJoined, label: 'Projects joined'),
                      _RankMetric(value: snapshot.missionsSubmitted, label: 'Challenges submitted'),
                      _RankMetric(value: snapshot.postsPublished, label: 'Posts published'),
                      _RankMetric(value: snapshot.liveSessionsHosted, label: 'Live sessions hosted'),
                    ],
                  ),
                  const SizedBox(height: 15),
                  Row(
                    children: [
                      Text(
                        'HelloDev ${snapshot.appPoints}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 13),
                      Text(
                        'External platforms ${snapshot.platformPoints}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: colors.outlineVariant),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                'Connected platforms',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _connectProfiles(
                  context,
                  ref,
                  existingAccounts: connectedAccounts,
                ),
                child: const Text('Manage'),
              ),
            ],
          ),
          Text(
            'Codeforces solve counts are sampled from the latest 10,000 public submissions; they are not an all-time total.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 6),
          accounts.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: LinearProgressIndicator(minHeight: 2),
            ),
            error: (error, stackTrace) => _RankLoadError(
              onRetry: () => ref.invalidate(developerPlatformAccountsProvider),
            ),
            data: (items) {
              if (items.isEmpty) {
                return Text(
                  'No profile statistics have been linked yet.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.4,
                  ),
                );
              }
              return Column(
                children: [
                  for (final account in items)
                    _PlatformAccountRow(account: account),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: colors.outlineVariant),
          const SizedBox(height: 12),
          Text(
            'Coding websites',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Open each site directly. Sign in on that site when it asks; HelloDev never asks you to paste a profile URL here.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 4),
          _CodingWebsiteRow(
            label: 'LeetCode',
            description: 'Practice data structures and algorithms',
            mark: 'LC',
            url: 'https://leetcode.com/',
          ),
          _CodingWebsiteRow(
            label: 'Codeforces',
            description: 'Competitive programming and contests',
            mark: 'CF',
            url: 'https://codeforces.com/',
          ),
          _CodingWebsiteRow(
            label: 'Stack Overflow',
            description: 'Ask questions and share technical answers',
            mark: 'SO',
            url: 'https://stackoverflow.com/',
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: colors.outlineVariant),
          const SizedBox(height: 12),
          Text(
            'Ways to earn HelloDev XP',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 9),
          const _RewardActionRow(
            icon: Icons.verified_outlined,
            title: 'Get an answer accepted',
            points: 25,
          ),
          const _RewardActionRow(
            icon: Icons.groups_2_outlined,
            title: 'Join a project as a contributor',
            points: 10,
          ),
          const _RewardActionRow(
            icon: Icons.flag_outlined,
            title: 'Submit a community mission',
            points: 5,
          ),
          const SizedBox(height: 15),
          Divider(height: 1, color: colors.outlineVariant),
          const SizedBox(height: 12),
          Text(
            'Recent contribution history',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 5),
          contributionEvents.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: LinearProgressIndicator(minHeight: 2),
            ),
            error: (error, stackTrace) => _RankLoadError(
              onRetry: () => ref.invalidate(developerContributionEventsProvider),
            ),
            data: (events) {
              if (events.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    'Your first accepted solution, project contribution or mission submission will appear here.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                );
              }
              return Column(
                children: [
                  for (final event in events)
                    _ContributionEventRow(event: event),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RankMetric extends StatelessWidget {
  const _RankMetric({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: 150,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value.toString(),
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
              height: 1.05,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlatformAccountRow extends StatelessWidget {
  const _PlatformAccountRow({required this.account});

  final DeveloperPlatformAccount account;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          _PlatformGlyph(platform: account.platform),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.label,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  '@${account.handle}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                Text(
                  account.metricSummary,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '+${account.platformPoints}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w900,
            ),
          ),
          IconButton(
            tooltip: 'Open public profile',
            visualDensity: VisualDensity.compact,
            onPressed: () => launchUrl(
              Uri.parse(account.profileUrl),
              mode: LaunchMode.externalApplication,
            ),
            icon: const Icon(Icons.open_in_new_rounded, size: 17),
          ),
        ],
      ),
    );
  }
}

class _PlatformGlyph extends StatelessWidget {
  const _PlatformGlyph({required this.platform});

  final String platform;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final mark = switch (platform) {
      'leetcode' => 'LC',
      'codeforces' => 'CF',
      'stackoverflow' => 'SO',
      _ => 'DEV',
    };
    return Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        shape: BoxShape.circle,
      ),
      child: Text(
        mark,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w900,
          letterSpacing: -.3,
        ),
      ),
    );
  }
}

class _RankTierTrail extends StatelessWidget {
  const _RankTierTrail({required this.points});

  final int points;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final current = DeveloperRankTier.fromPoints(points);
    return Row(
      children: [
        for (final tier in DeveloperRankTier.values)
          Expanded(
            child: Column(
              children: [
                _RankEmblem(
                  tier: tier,
                  size: 34,
                  unlocked: points >= tier.minimumPoints,
                ),
                const SizedBox(height: 3),
                Text(
                  switch (tier) {
                    DeveloperRankTier.rookie => 'Rookie',
                    DeveloperRankTier.builder => 'Builder',
                    DeveloperRankTier.solver => 'Solver',
                    DeveloperRankTier.engineer => 'Engineer',
                    DeveloperRankTier.architect => 'Architect',
                    DeveloperRankTier.legend => 'Legend',
                  },
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: current == tier
                        ? colors.primary
                        : colors.onSurfaceVariant,
                    fontWeight: current == tier
                        ? FontWeight.w900
                        : FontWeight.w600,
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _RankEmblem extends StatelessWidget {
  const _RankEmblem({
    required this.tier,
    required this.size,
    this.unlocked = true,
  });

  final DeveloperRankTier tier;
  final double size;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final index = DeveloperRankTier.values.indexOf(tier);
    return CustomPaint(
      size: Size.square(size),
      painter: _RankEmblemPainter(
        primary: unlocked ? colors.primary : colors.outline,
        secondary: unlocked ? colors.tertiary : colors.outlineVariant,
        surface: colors.surface,
        level: index,
      ),
    );
  }
}

class _RankEmblemPainter extends CustomPainter {
  const _RankEmblemPainter({
    required this.primary,
    required this.secondary,
    required this.surface,
    required this.level,
  });

  final Color primary;
  final Color secondary;
  final Color surface;
  final int level;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final unit = size.shortestSide / 72;
    final outer = Path();
    for (var i = 0; i < 12; i++) {
      final angle = (i * 3.141592653589793 / 6) - 1.5707963267948966;
      final radius = (i.isEven ? 31.0 : 26.0) * unit;
      final point = Offset(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle),
      );
      if (i == 0) {
        outer.moveTo(point.dx, point.dy);
      } else {
        outer.lineTo(point.dx, point.dy);
      }
    }
    outer.close();

    canvas.drawPath(
      outer,
      Paint()
        ..shader = LinearGradient(
          colors: [primary, secondary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * unit
        ..color = surface,
    );
    canvas.drawCircle(
      center,
      21 * unit,
      Paint()..color = surface,
    );
    canvas.drawCircle(
      center,
      17.5 * unit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4 * unit
        ..color = primary,
    );

    final fill = Paint()..color = primary;
    final stroke = Paint()
      ..color = primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * unit
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Every tier gets its own hand-drawn mark rather than a stock icon.
    switch (level) {
      case 0:
        final star = Path();
        for (var pointIndex = 0; pointIndex < 10; pointIndex++) {
          final angle = -math.pi / 2 + pointIndex * math.pi / 5;
          final radius = (pointIndex.isEven ? 10.5 : 4.8) * unit;
          final point = Offset(
            center.dx + math.cos(angle) * radius,
            center.dy + math.sin(angle) * radius,
          );
          if (pointIndex == 0) {
            star.moveTo(point.dx, point.dy);
          } else {
            star.lineTo(point.dx, point.dy);
          }
        }
        star.close();
        canvas.drawPath(star, fill);
      case 1:
        final hammerHead = Path()
          ..moveTo(center.dx - 7 * unit, center.dy - 7 * unit)
          ..lineTo(center.dx + 3 * unit, center.dy - 7 * unit)
          ..lineTo(center.dx + 7 * unit, center.dy - 3 * unit)
          ..lineTo(center.dx + 3 * unit, center.dy + 1 * unit)
          ..lineTo(center.dx - 7 * unit, center.dy + 1 * unit)
          ..close();
        canvas.drawPath(hammerHead, fill);
        canvas.drawLine(
          Offset(center.dx - 1 * unit, center.dy - 1 * unit),
          Offset(center.dx + 8 * unit, center.dy + 10 * unit),
          stroke,
        );
      case 2:
        canvas.drawCircle(
          Offset(center.dx, center.dy - 2 * unit),
          7.5 * unit,
          stroke,
        );
        canvas.drawLine(
          Offset(center.dx - 4.5 * unit, center.dy + 5 * unit),
          Offset(center.dx + 4.5 * unit, center.dy + 5 * unit),
          stroke,
        );
        canvas.drawLine(
          Offset(center.dx - 3.5 * unit, center.dy + 8 * unit),
          Offset(center.dx + 3.5 * unit, center.dy + 8 * unit),
          stroke,
        );
        canvas.drawLine(
          Offset(center.dx - 1.5 * unit, center.dy - 11 * unit),
          Offset(center.dx - 1.5 * unit, center.dy - 14 * unit),
          stroke,
        );
      case 3:
        canvas.drawCircle(center, 8.5 * unit, stroke);
        canvas.drawCircle(center, 3 * unit, stroke);
        for (var spoke = 0; spoke < 8; spoke++) {
          final angle = spoke * math.pi / 4;
          canvas.drawLine(
            Offset(
              center.dx + math.cos(angle) * 10 * unit,
              center.dy + math.sin(angle) * 10 * unit,
            ),
            Offset(
              center.dx + math.cos(angle) * 14 * unit,
              center.dy + math.sin(angle) * 14 * unit,
            ),
            stroke,
          );
        }
      case 4:
        final roof = Path()
          ..moveTo(center.dx - 12 * unit, center.dy - 4 * unit)
          ..lineTo(center.dx, center.dy - 13 * unit)
          ..lineTo(center.dx + 12 * unit, center.dy - 4 * unit);
        canvas.drawPath(roof, stroke);
        for (var column = -1; column <= 1; column++) {
          final x = center.dx + column * 7 * unit;
          canvas.drawLine(
            Offset(x, center.dy - 3 * unit),
            Offset(x, center.dy + 10 * unit),
            stroke,
          );
        }
        canvas.drawLine(
          Offset(center.dx - 13 * unit, center.dy + 11 * unit),
          Offset(center.dx + 13 * unit, center.dy + 11 * unit),
          stroke,
        );
      case 5:
        final crown = Path()
          ..moveTo(center.dx - 13 * unit, center.dy - 8 * unit)
          ..lineTo(center.dx - 8 * unit, center.dy + 1 * unit)
          ..lineTo(center.dx, center.dy - 11 * unit)
          ..lineTo(center.dx + 8 * unit, center.dy + 1 * unit)
          ..lineTo(center.dx + 13 * unit, center.dy - 8 * unit)
          ..lineTo(center.dx + 10 * unit, center.dy + 9 * unit)
          ..lineTo(center.dx - 10 * unit, center.dy + 9 * unit)
          ..close();
        canvas.drawPath(crown, fill);
        canvas.drawLine(
          Offset(center.dx - 9 * unit, center.dy + 12 * unit),
          Offset(center.dx + 9 * unit, center.dy + 12 * unit),
          stroke,
        );
    }

    final pipPaint = Paint()..color = surface;
    for (var i = 0; i <= level; i++) {
      final angle = -1.5707963267948966 + (i * 0.33);
      final point = Offset(
        center.dx + 26 * unit * math.cos(angle),
        center.dy + 26 * unit * math.sin(angle),
      );
      canvas.drawCircle(point, 1.5 * unit, pipPaint);
    }

    if (level >= 4) {
      final ribbon = Path()
        ..moveTo(center.dx - 13 * unit, center.dy + 25 * unit)
        ..lineTo(center.dx - 11 * unit, center.dy + 34 * unit)
        ..lineTo(center.dx - 5 * unit, center.dy + 30 * unit)
        ..lineTo(center.dx, center.dy + 35 * unit)
        ..lineTo(center.dx + 1 * unit, center.dy + 24 * unit)
        ..close();
      canvas.drawPath(
        ribbon,
        Paint()..color = secondary,
      );
      final secondRibbon = Path()
        ..moveTo(center.dx + 5 * unit, center.dy + 24 * unit)
        ..lineTo(center.dx + 8 * unit, center.dy + 35 * unit)
        ..lineTo(center.dx + 14 * unit, center.dy + 30 * unit)
        ..lineTo(center.dx + 18 * unit, center.dy + 35 * unit)
        ..lineTo(center.dx + 18 * unit, center.dy + 24 * unit)
        ..close();
      canvas.drawPath(secondRibbon, Paint()..color = primary);
    }
  }

  @override
  bool shouldRepaint(covariant _RankEmblemPainter oldDelegate) =>
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.surface != surface ||
      oldDelegate.level != level;
}

class _RankLoadError extends StatelessWidget {
  const _RankLoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: onRetry,
      icon: const Icon(Icons.refresh_rounded, size: 16),
      label: const Text('Could not load ranking. Retry'),
    ),
  );
}


class _CodingWebsiteRow extends StatelessWidget {
  const _CodingWebsiteRow({
    required this.label,
    required this.description,
    required this.mark,
    required this.url,
  });

  final String label;
  final String description;
  final String mark;
  final String url;

  Future<void> _open(BuildContext context) async {
    final launched = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open $label.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          _PlatformGlyph(platform: mark == 'LC'
              ? 'leetcode'
              : mark == 'CF'
                  ? 'codeforces'
                  : 'stackoverflow'),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                )),
                Text(description, style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                )),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: () => _open(context),
            icon: const Icon(Icons.open_in_new_rounded, size: 15),
            label: const Text('Open'),
          ),
        ],
      ),
    );
  }
}

class _RewardActionRow extends StatelessWidget {
  const _RewardActionRow({
    required this.icon,
    required this.title,
    required this.points,
  });

  final IconData icon;
  final String title;
  final int points;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, color: colors.primary, size: 19),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: Theme.of(context).textTheme.bodySmall)),
          Text(
            '+$points XP',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContributionEventRow extends StatelessWidget {
  const _ContributionEventRow({required this.event});

  final DeveloperContributionEvent event;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final icon = switch (event.eventType) {
      'accepted_solution' => Icons.verified_rounded,
      'project_collaboration' => Icons.groups_2_rounded,
      'mission_submission' => Icons.flag_rounded,
      _ => Icons.stars_rounded,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: colors.primary, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title, style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                )),
                Text(
                  event.description,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.3,
                  ),
                ),
                Text(
                  '${event.createdAt.day.toString().padLeft(2, '0')}/${event.createdAt.month.toString().padLeft(2, '0')}/${event.createdAt.year}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '+${event.points} XP',
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}
