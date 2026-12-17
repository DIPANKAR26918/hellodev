import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../social/application/social_providers.dart';
import '../application/creator_tools_providers.dart';
import '../domain/creator_tools_models.dart';

class CreatorDraftEditorScreen extends ConsumerStatefulWidget {
  const CreatorDraftEditorScreen({required this.draftId, super.key});
  final String draftId;

  @override
  ConsumerState<CreatorDraftEditorScreen> createState() =>
      _CreatorDraftEditorScreenState();
}

class _CreatorDraftEditorScreenState
    extends ConsumerState<CreatorDraftEditorScreen> {
  final _title = TextEditingController();
  final _caption = TextEditingController();
  final _repository = TextEditingController();
  final _project = TextEditingController();
  String? _loadedId;
  String _visibility = 'public';
  List<String> _topicSlugs = const [];
  List<String> _techStack = const [];
  DateTime? _scheduledAt;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _caption.dispose();
    _repository.dispose();
    _project.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final draftAsync = ref.watch(creatorDraftProvider(widget.draftId));
    final topicsAsync = ref.watch(creatorTopicsProvider);
    final colors = Theme.of(context).colorScheme;

    return SafeArea(
      child: draftAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('This draft could not be opened.'),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () =>
                    ref.invalidate(creatorDraftProvider(widget.draftId)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: (draft) {
          _load(draft);
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 34),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          draft.status == 'failed'
                              ? 'Fix scheduled post'
                              : 'Edit ${draft.postFormat}',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                      ),
                      Chip(
                        label: Text(draft.status.toUpperCase()),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Saved drafts stay private until you publish them.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _title,
                    maxLength: 120,
                    decoration: const InputDecoration(labelText: 'Title'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _caption,
                    minLines: 4,
                    maxLines: 10,
                    maxLength: 3000,
                    decoration: const InputDecoration(
                      labelText: 'Caption',
                      hintText: 'Explain what you built and what you learned.',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _repository,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Repository URL',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _project,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Live project URL',
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Topics',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  topicsAsync.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (error, stack) =>
                        const Text('Topics are temporarily unavailable.'),
                    data: (topics) => Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        for (final topic in topics)
                          FilterChip(
                            label: Text(topic.label),
                            selected: _topicSlugs.contains(topic.slug),
                            onSelected: _busy
                                ? null
                                : (selected) {
                                    setState(() {
                                      if (selected && _topicSlugs.length < 5) {
                                        _topicSlugs = [
                                          ..._topicSlugs,
                                          topic.slug,
                                        ];
                                      } else {
                                        _topicSlugs = _topicSlugs
                                            .where((slug) => slug != topic.slug)
                                            .toList();
                                      }
                                    });
                                  },
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  DropdownButtonFormField<String>(
                    initialValue: _visibility,
                    decoration: const InputDecoration(labelText: 'Audience'),
                    items: const [
                      DropdownMenuItem(value: 'public', child: Text('Public')),
                      DropdownMenuItem(
                        value: 'followers',
                        child: Text('Accepted followers'),
                      ),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _visibility = value);
                            }
                          },
                  ),
                  const SizedBox(height: 18),
                  _MediaInfo(media: draft.media),
                  if (_scheduledAt != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Scheduled for ${_date(_scheduledAt!)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  if (draft.lastError != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.errorContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        draft.lastError!,
                        style: TextStyle(color: colors.onErrorContainer),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _save(draft),
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Save changes'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _chooseSchedule(draft),
                    icon: const Icon(Icons.schedule_rounded),
                    label: Text(
                      _scheduledAt == null
                          ? 'Schedule post'
                          : 'Change schedule',
                    ),
                  ),
                  if (_scheduledAt != null || draft.isScheduled)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _save(draft, clearSchedule: true),
                      child: const Text('Remove schedule'),
                    ),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : () => _publishNow(draft),
                    icon: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.publish_rounded),
                    label: Text(_busy ? 'Working…' : 'Publish now'),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _busy ? null : () => _delete(draft),
                    icon: Icon(Icons.delete_outline, color: colors.error),
                    label: Text(
                      'Delete draft',
                      style: TextStyle(color: colors.error),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _load(CreatorDraft draft) {
    if (_loadedId == draft.id) return;
    _loadedId = draft.id;
    _title.text = draft.title ?? '';
    _caption.text = draft.body;
    _repository.text = draft.repositoryUrl ?? '';
    _project.text = draft.projectUrl ?? '';
    _visibility = draft.visibility;
    _techStack = draft.techStack;
    _topicSlugs = List.of(draft.topicSlugs);
    _scheduledAt = draft.scheduledAt;
  }

  Future<void> _save(CreatorDraft draft, {bool clearSchedule = false}) async {
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) return;
    final scheduledAt = clearSchedule ? null : _scheduledAt;
    if (scheduledAt != null && !scheduledAt.isAfter(DateTime.now())) {
      _message('Choose a future date and time.');
      return;
    }
    setState(() => _busy = true);
    try {
      await repository.updateCreatorDraft(
        draftId: draft.id,
        caption: _caption.text,
        title: _title.text,
        repositoryUrl: _repository.text,
        projectUrl: _project.text,
        techStack: _techStack,
        topicSlugs: _topicSlugs,
        visibility: _visibility,
        scheduledAt: scheduledAt,
      );
      if (clearSchedule) setState(() => _scheduledAt = null);
      ref.invalidate(creatorDraftsProvider);
      ref.invalidate(creatorDraftProvider(draft.id));
      _message(scheduledAt == null ? 'Draft saved.' : 'Post scheduled.');
    } catch (_) {
      _message('Could not save this draft. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseSchedule(CreatorDraft draft) async {
    final now = DateTime.now();
    final initial =
        _scheduledAt ?? draft.scheduledAt ?? now.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    final value = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (!value.isAfter(DateTime.now())) {
      _message('Choose a future date and time.');
      return;
    }
    setState(() => _scheduledAt = value);
    await _save(draft);
  }

  Future<void> _publishNow(CreatorDraft draft) async {
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) return;
    if (_caption.text.trim().isEmpty) {
      _message('Add a caption before publishing.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Publish this post now?'),
        content: const Text(
          'The post will become visible to its selected audience.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Publish'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await repository.updateCreatorDraft(
        draftId: draft.id,
        caption: _caption.text,
        title: _title.text,
        repositoryUrl: _repository.text,
        projectUrl: _project.text,
        techStack: _techStack,
        topicSlugs: _topicSlugs,
        visibility: _visibility,
        scheduledAt: null,
      );
      await repository.publishCreatorDraft(draft.id);
      ref.invalidate(creatorDraftsProvider);
      ref.invalidate(creatorAnalyticsProvider);
      ref.invalidate(homeFeedProvider(false));
      ref.invalidate(homeFeedProvider(true));
      ref.invalidate(reelsFeedProvider);
      ref.invalidate(popularReelsProvider);
      if (mounted) context.go(AppRoutes.feed);
    } catch (_) {
      _message('Could not publish this draft. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(CreatorDraft draft) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this draft?'),
        content: const Text(
          'This will also remove its private uploaded media.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) return;
    setState(() => _busy = true);
    try {
      await repository.deleteCreatorDraft(draft.id);
      ref.invalidate(creatorDraftsProvider);
      if (mounted) context.go(AppRoutes.creatorStudioPath());
    } catch (_) {
      _message('Could not delete this draft.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }
}

class _MediaInfo extends StatelessWidget {
  const _MediaInfo({required this.media});
  final List<CreatorDraftMedia> media;

  @override
  Widget build(BuildContext context) {
    if (media.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Attached media',
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 8),
        for (final item in media) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              border: Border.all(color: colors.outlineVariant),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: SizedBox(
                    width: 60,
                    height: 60,
                    child: (item.thumbnailUrl ?? item.url) == null
                        ? const Icon(Icons.broken_image_outlined)
                        : Image.network(
                            item.thumbnailUrl ?? item.url!,
                            fit: BoxFit.cover,
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.mediaType == 'video' ? 'Video' : 'Image'),
                      if (item.altText.isNotEmpty)
                        Text(
                          'Alt text: ${item.altText}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      if (item.captionTracks.isNotEmpty)
                        Text(
                          '${item.captionTracks.length} timed subtitle cues',
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      if (item.transcript.isNotEmpty)
                        Text(
                          'Transcript: ${item.transcript}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

String _date(DateTime value) {
  final local = value.toLocal();
  return '${local.day.toString().padLeft(2, '0')}/'
      '${local.month.toString().padLeft(2, '0')}/'
      '${local.year} '
      '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
}
