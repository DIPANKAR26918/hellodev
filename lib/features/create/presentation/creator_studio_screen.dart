import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../application/creator_tools_providers.dart';
import '../domain/creator_tools_models.dart';

class CreatorStudioScreen extends ConsumerWidget {
  const CreatorStudioScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drafts = ref.watch(creatorDraftsProvider);
    final analytics = ref.watch(creatorAnalyticsProvider);
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: DefaultTabController(
            length: 3,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Creator Studio',
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Prepare, schedule and understand your work.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () => context.go(AppRoutes.create),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Create'),
                      ),
                    ],
                  ),
                ),
                const TabBar(
                  tabs: [
                    Tab(text: 'Drafts'),
                    Tab(text: 'Scheduled'),
                    Tab(text: 'Insights'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      drafts.when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (error, stack) => _StudioError(
                          retry: () => ref.invalidate(creatorDraftsProvider),
                        ),
                        data: (items) => _DraftList(
                          drafts: items
                              .where((d) => d.status == 'draft')
                              .toList(),
                          emptyTitle: 'Nothing saved yet.',
                          emptyBody:
                              'Save unfinished posts here and return when ready.',
                        ),
                      ),
                      drafts.when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (error, stack) => _StudioError(
                          retry: () => ref.invalidate(creatorDraftsProvider),
                        ),
                        data: (items) => _DraftList(
                          drafts: items
                              .where(
                                (d) =>
                                    d.status == 'scheduled' ||
                                    d.status == 'failed',
                              )
                              .toList(),
                          emptyTitle: 'No scheduled posts.',
                          emptyBody:
                              'Choose a future date and time when planning a post.',
                        ),
                      ),
                      analytics.when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (error, stack) => _StudioError(
                          retry: () => ref.invalidate(creatorAnalyticsProvider),
                        ),
                        data: (value) => _Insights(analytics: value),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DraftList extends StatelessWidget {
  const _DraftList({
    required this.drafts,
    required this.emptyTitle,
    required this.emptyBody,
  });

  final List<CreatorDraft> drafts;
  final String emptyTitle;
  final String emptyBody;

  @override
  Widget build(BuildContext context) {
    if (drafts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.edit_note_rounded, size: 42),
              const SizedBox(height: 12),
              Text(
                emptyTitle,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 5),
              Text(emptyBody, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: drafts.length,
      separatorBuilder: (context, index) => const SizedBox(height: 9),
      itemBuilder: (context, index) {
        final draft = drafts[index];
        final media = draft.media.isEmpty ? null : draft.media.first;
        final imageUrl = media?.thumbnailUrl ?? media?.url;
        return Material(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(15),
          child: InkWell(
            borderRadius: BorderRadius.circular(15),
            onTap: () => context.push(AppRoutes.creatorDraftPath(draft.id)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 64,
                      height: 64,
                      color: Theme.of(
                        context,
                      ).colorScheme.surfaceContainerHighest,
                      child: imageUrl == null
                          ? Icon(
                              draft.postFormat == 'reel'
                                  ? Icons.play_circle_outline
                                  : Icons.notes_rounded,
                            )
                          : Image.network(
                              imageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stack) =>
                                  const Icon(Icons.broken_image_outlined),
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          draft.title?.isNotEmpty == true
                              ? draft.title!
                              : draft.body.isNotEmpty
                              ? draft.body
                              : 'Untitled ' + draft.postFormat,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          draft.postFormat == 'reel' ? 'Reel' : 'Post',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        if (draft.scheduledAt != null)
                          Text(
                            'Scheduled ' + _date(draft.scheduledAt!),
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        if (draft.lastError != null)
                          Text(
                            draft.lastError!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                          ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Insights extends StatelessWidget {
  const _Insights({required this.analytics});
  final CreatorAnalytics analytics;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final values = analytics.lastSevenDays;
    final maximum = values.fold<int>(1, (max, day) {
      final total = day.posts + day.likes + day.comments + day.reposts;
      return total > max ? total : max;
    });
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Text(
          'Publishing overview',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 5),
        Text(
          'Based on real published posts and recorded engagement. Views and impressions are not currently tracked.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _Metric(label: 'Published', value: analytics.publishedPosts),
            _Metric(label: 'Likes', value: analytics.likes),
            _Metric(label: 'Comments', value: analytics.comments),
            _Metric(label: 'Reposts', value: analytics.reposts),
          ],
        ),
        const SizedBox(height: 22),
        Text(
          'Last 7 days',
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final day in values)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Tooltip(
                      message:
                          day.posts.toString() +
                          ' posts, ' +
                          day.likes.toString() +
                          ' likes, ' +
                          day.comments.toString() +
                          ' comments, ' +
                          day.reposts.toString() +
                          ' reposts',
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            (day.posts + day.likes + day.comments + day.reposts)
                                .toString(),
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          const SizedBox(height: 5),
                          Container(
                            height:
                                100 *
                                (day.posts +
                                    day.likes +
                                    day.comments +
                                    day.reposts) /
                                maximum,
                            constraints: const BoxConstraints(minHeight: 3),
                            decoration: BoxDecoration(
                              color: colors.primary,
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _weekday(day.day),
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Daily activity combines posts, likes, comments and reposts. It is not an impression count.',
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant),
        ),
      ],
    );
  }

  String _weekday(DateTime day) =>
      const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][day.weekday - 1];
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Container(
    width: (MediaQuery.sizeOf(context).width - 56) / 2,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(15),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value.toString(),
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 3),
        Text(label, style: Theme.of(context).textTheme.labelMedium),
      ],
    ),
  );
}

class _StudioError extends StatelessWidget {
  const _StudioError({required this.retry});
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Creator Studio could not load.'),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: retry, child: const Text('Retry')),
      ],
    ),
  );
}

String _date(DateTime value) {
  final local = value.toLocal();
  return local.day.toString().padLeft(2, '0') +
      '/' +
      local.month.toString().padLeft(2, '0') +
      '/' +
      local.year.toString() +
      ' ' +
      local.hour.toString().padLeft(2, '0') +
      ':' +
      local.minute.toString().padLeft(2, '0');
}
