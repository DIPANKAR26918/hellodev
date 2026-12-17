import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/router/app_routes.dart';
import '../../social/application/social_providers.dart';
import '../../social/domain/social_models.dart';
import '../application/creator_tools_providers.dart';
import 'creator_video_editor_screen.dart';

class CreateScreen extends ConsumerStatefulWidget {
  const CreateScreen({super.key});

  @override
  ConsumerState<CreateScreen> createState() => _CreateScreenState();
}

enum _CreateMode { post, reel, story }

class _CreateScreenState extends ConsumerState<CreateScreen> {
  final _captionController = TextEditingController();
  final _titleController = TextEditingController();
  final _picker = ImagePicker();

  List<XFile> _media = const [];
  List<String> _altTexts = const [];
  List<String> _transcripts = const [];
  List<SocialCaptionCue> _captionTracks = const [];
  List<String> _selectedTopics = const [];
  XFile? _coverFile;
  String _visibility = 'public';

  _CreateMode _mode = _CreateMode.post;
  bool _modeFromRouteResolved = false;
  bool _publishing = false;
  double _progress = 0;

  @override
  void dispose() {
    _captionController.dispose();
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_modeFromRouteResolved) {
      final requestedMode = GoRouterState.of(
        context,
      ).uri.queryParameters['mode'];
      _mode = switch (requestedMode) {
        'reel' => _CreateMode.reel,
        'story' => _CreateMode.story,
        _ => _CreateMode.post,
      };
      _modeFromRouteResolved = true;
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final topics = ref.watch(creatorTopicsProvider);

    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 38),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Create',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.8,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => context.go(AppRoutes.creatorStudioPath()),
                    icon: const Icon(
                      Icons.dashboard_customize_outlined,
                      size: 18,
                    ),
                    label: const Text('Creator Studio'),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                'Share a build, a demo or a moment from your work.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 19),
              _ModeSelector(
                selected: _mode,
                onChanged: _publishing
                    ? null
                    : (value) {
                        setState(() {
                          _mode = value;
                          _media = const [];
                          _altTexts = const [];
                          _transcripts = const [];
                          _captionTracks = const [];
                          _coverFile = null;
                          _selectedTopics = const [];
                        });
                      },
              ),
              const SizedBox(height: 20),
              _MediaPickerPanel(
                mode: _mode,
                media: _media,
                onPick: _publishing ? null : _pickMedia,
                onRemove: _publishing ? null : _removeMedia,
              ),
              if (_media.isNotEmpty && _mode != _CreateMode.story) ...[
                const SizedBox(height: 16),
                Text(
                  'Accessibility',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Describe the important visual information. Add a transcript for spoken video content.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 9),
                for (var index = 0; index < _media.length; index++) ...[
                  TextField(
                    key: ValueKey('alt-text-$index'),
                    maxLength: 500,
                    onChanged: (value) => _altTexts[index] = value,
                    decoration: InputDecoration(
                      labelText: 'Alt text · ${_media[index].name}',
                      hintText: 'Describe what appears in this media.',
                      counterText: '',
                    ),
                  ),
                  if (_isVideo(_media[index])) ...[
                    const SizedBox(height: 8),
                    TextField(
                      key: ValueKey('transcript-$index'),
                      minLines: 2,
                      maxLines: 5,
                      maxLength: 10000,
                      onChanged: (value) => _transcripts[index] = value,
                      decoration: const InputDecoration(
                        labelText: 'Video transcript (optional)',
                        hintText:
                            'Add the spoken words for people who cannot hear the audio.',
                        counterText: '',
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                ],
              ],
              if (_mode == _CreateMode.reel) ...[
                OutlinedButton.icon(
                  onPressed: _publishing ? null : _chooseCover,
                  icon: const Icon(Icons.image_outlined),
                  label: Text(
                    _coverFile == null
                        ? 'Choose Reel cover image'
                        : 'Cover: ${_coverFile!.name}',
                  ),
                ),
                if (_coverFile != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _publishing
                          ? null
                          : () => setState(() => _coverFile = null),
                      child: const Text('Remove cover'),
                    ),
                  ),
              ],
              if (_mode == _CreateMode.reel && _media.length == 1) ...[
                OutlinedButton.icon(
                  onPressed: _publishing ? null : _editReelVideo,
                  icon: const Icon(Icons.tune_rounded),
                  label: const Text('Trim video & add subtitles'),
                ),
                if (_captionTracks.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(
                      '${_captionTracks.length} timed subtitle cues added',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 18),
              if (_mode != _CreateMode.story) ...[
                TextField(
                  controller: _titleController,
                  maxLength: 120,
                  decoration: const InputDecoration(
                    labelText: 'Title (optional)',
                    hintText: 'Give your build a clear name',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Topics',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Choose up to five topics to help developers discover your work.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                topics.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (error, stack) => Text(
                    'Topics could not be loaded. You can still save this draft.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.error,
                    ),
                  ),
                  data: (items) => Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final topic in items)
                        FilterChip(
                          label: Text(topic.label),
                          selected: _selectedTopics.contains(topic.slug),
                          onSelected: _publishing
                              ? null
                              : (selected) {
                                  setState(() {
                                    if (selected &&
                                        _selectedTopics.length < 5) {
                                      _selectedTopics = [
                                        ..._selectedTopics,
                                        topic.slug,
                                      ];
                                    } else {
                                      _selectedTopics = _selectedTopics
                                          .where((slug) => slug != topic.slug)
                                          .toList(growable: false);
                                    }
                                  });
                                },
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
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
                  onChanged: _publishing
                      ? null
                      : (value) {
                          if (value != null) {
                            setState(() => _visibility = value);
                          }
                        },
                ),
                const SizedBox(height: 14),
              ],
              TextField(
                controller: _captionController,
                minLines: 3,
                maxLines: 7,
                maxLength: _mode == _CreateMode.story ? 280 : 3000,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: _mode == _CreateMode.story
                      ? 'Add a story caption'
                      : 'Write a caption or build update',
                  hintText: switch (_mode) {
                    _CreateMode.post =>
                      'What did you build? What did you learn? What feedback would help?',
                    _CreateMode.reel =>
                      'Explain the demo, the tool or the engineering idea behind this Reel.',
                    _CreateMode.story =>
                      'A short thought for the next 24 hours.',
                  },
                  alignLabelWithHint: true,
                ),
              ),
              if (_publishing) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: _progress == 0 ? null : _progress,
                ),
                const SizedBox(height: 7),
                Text(
                  'Uploading ${(_progress * 100).round()}%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 17),
              FilledButton.icon(
                onPressed: _publishing ? null : _publish,
                icon: _publishing
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.publish_rounded),
                label: Text(
                  _publishing
                      ? 'Publishing…'
                      : switch (_mode) {
                          _CreateMode.post => 'Share post',
                          _CreateMode.reel => 'Publish Reel',
                          _CreateMode.story => 'Share story',
                        },
                ),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
              ),
              if (_mode != _CreateMode.story) ...[
                const SizedBox(height: 9),
                OutlinedButton.icon(
                  onPressed: _publishing ? null : _saveDraft,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Save draft'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _publishing ? null : _scheduleDraft,
                  icon: const Icon(Icons.schedule_rounded),
                  label: const Text('Schedule publishing'),
                ),
              ],
              const SizedBox(height: 11),
              Text(
                _mode == _CreateMode.story
                    ? 'Stories disappear from the active story rail after 24 hours.'
                    : 'Your media remains in private storage. Only the selected audience can view the published post.',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickMedia() async {
    try {
      switch (_mode) {
        case _CreateMode.post:
          final files = await _picker.pickMultiImage(limit: 10);
          if (!mounted || files.isEmpty) return;
          setState(() {
            _media = files;
            _altTexts = List<String>.filled(files.length, '');
            _transcripts = List<String>.filled(files.length, '');
          });
          break;
        case _CreateMode.reel:
          final file = await _picker.pickVideo(source: ImageSource.gallery);
          if (!mounted || file == null) return;
          setState(() {
            _media = [file];
            _altTexts = [''];
            _transcripts = [''];
            _captionTracks = const [];
            _coverFile = null;
          });
          break;
        case _CreateMode.story:
          final file = await _picker.pickMedia();
          if (!mounted || file == null) return;
          setState(() {
            _media = [file];
            _altTexts = [''];
            _transcripts = [''];
          });
          break;
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Could not open media picker. Please try again.');
      }
    }
  }

  Future<void> _editReelVideo() async {
    if (_media.length != 1 || !_isVideo(_media.single)) {
      _showMessage('Choose one video before opening the Reel editor.');
      return;
    }
    final result = await context.push<CreatorVideoEditResult>(
      AppRoutes.creatorVideoEditorPath(),
      extra: CreatorVideoEditorArgs(
        videoFile: _media.single,
        captionTracks: _captionTracks,
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _media = [result.videoFile];
      _captionTracks = result.captionTracks;
    });
  }

  Future<void> _chooseCover() async {
    final file = await _picker.pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;
    setState(() => _coverFile = file);
  }

  void _removeMedia(int index) {
    setState(() {
      _media = [..._media]..removeAt(index);
      _altTexts = [..._altTexts]..removeAt(index);
      _transcripts = [..._transcripts]..removeAt(index);
      if (_media.isEmpty) _captionTracks = const [];
    });
  }

  Future<void> _publish() async {
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) {
      _showMessage('Sign in before publishing.');
      return;
    }
    if (_mode != _CreateMode.post && _media.isEmpty) {
      _showMessage('Choose a photo or video first.');
      return;
    }
    if (_mode == _CreateMode.reel &&
        (_media.length != 1 || !_isVideo(_media.first))) {
      _showMessage('A Reel needs one video file.');
      return;
    }
    if (_mode == _CreateMode.post && _media.any(_isVideo)) {
      _showMessage('Use the Reel option to publish a video.');
      return;
    }
    if (_mode == _CreateMode.story && _media.length != 1) {
      _showMessage('A story can contain one photo or video.');
      return;
    }
    if (_mode != _CreateMode.story && _captionController.text.trim().isEmpty) {
      _showMessage('Add a caption before publishing.');
      return;
    }

    setState(() {
      _publishing = true;
      _progress = 0;
    });

    try {
      if (_mode == _CreateMode.story) {
        await repository.publishStory(
          mediaFile: _media.single,
          caption: _captionController.text,
          onProgress: (value) {
            if (mounted) setState(() => _progress = value);
          },
        );
        ref.invalidate(storiesProvider);
      } else {
        await repository.publishPost(
          caption: _captionController.text,
          mediaFiles: _media,
          format: _mode == _CreateMode.reel ? 'reel' : 'post',
          title: _titleController.text,
          topicSlugs: _selectedTopics,
          altTexts: _altTexts,
          transcripts: _transcripts,
          captionTracks: _mode == _CreateMode.reel
              ? [_captionTracks]
              : const <List<SocialCaptionCue>>[],
          visibility: _visibility,
          coverFile: _mode == _CreateMode.reel ? _coverFile : null,
          onProgress: (value) {
            if (mounted) setState(() => _progress = value);
          },
        );
        ref.invalidate(homeFeedProvider(false));
        ref.invalidate(homeFeedProvider(true));
        ref.invalidate(reelsFeedProvider);
        ref.invalidate(popularReelsProvider);
        ref.invalidate(creatorAnalyticsProvider);
      }
      if (!mounted) return;
      _resetComposer();
      _showMessage(
        _mode == _CreateMode.story
            ? 'Your story is live for the next 24 hours.'
            : 'Your update has been published.',
      );
      context.go(AppRoutes.feed);
    } catch (_) {
      if (mounted) {
        _showMessage('Could not publish. Check your connection and try again.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _publishing = false;
          _progress = 0;
        });
      }
    }
  }

  Future<void> _saveDraft() async {
    await _createDraft();
  }

  Future<void> _scheduleDraft() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(hours: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
    );
    if (time == null || !mounted) return;
    final scheduledAt = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (!scheduledAt.isAfter(DateTime.now())) {
      _showMessage('Choose a future date and time.');
      return;
    }
    await _createDraft(scheduledAt: scheduledAt);
  }

  Future<void> _createDraft({DateTime? scheduledAt}) async {
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null) {
      _showMessage('Sign in before saving drafts.');
      return;
    }
    if (_mode == _CreateMode.reel &&
        (_media.length != 1 || !_isVideo(_media.first))) {
      _showMessage('A Reel draft needs exactly one video.');
      return;
    }
    if (_mode == _CreateMode.post && _media.any(_isVideo)) {
      _showMessage('Video files must be created as Reels.');
      return;
    }
    if (scheduledAt != null && _captionController.text.trim().isEmpty) {
      _showMessage('Add a caption before scheduling this post.');
      return;
    }

    setState(() {
      _publishing = true;
      _progress = 0;
    });
    try {
      await repository.createCreatorDraft(
        caption: _captionController.text,
        mediaFiles: _media,
        format: _mode == _CreateMode.reel ? 'reel' : 'post',
        title: _titleController.text,
        topicSlugs: _selectedTopics,
        altTexts: _altTexts,
        transcripts: _transcripts,
        captionTracks: _mode == _CreateMode.reel
            ? [_captionTracks]
            : const <List<SocialCaptionCue>>[],
        visibility: _visibility,
        coverFile: _mode == _CreateMode.reel ? _coverFile : null,
        scheduledAt: scheduledAt,
        onProgress: (value) {
          if (mounted) setState(() => _progress = value);
        },
      );
      ref.invalidate(creatorDraftsProvider);
      if (!mounted) return;
      _resetComposer();
      _showMessage(
        scheduledAt == null
            ? 'Draft saved to Creator Studio.'
            : 'Your post has been scheduled.',
      );
      context.go(AppRoutes.creatorStudioPath());
    } catch (_) {
      if (mounted) _showMessage('Could not save the draft. Please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _publishing = false;
          _progress = 0;
        });
      }
    }
  }

  void _resetComposer() {
    _captionController.clear();
    _titleController.clear();
    _media = const [];
    _altTexts = const [];
    _transcripts = const [];
    _captionTracks = const [];
    _selectedTopics = const [];
    _coverFile = null;
  }

  bool _isVideo(XFile file) {
    final type = file.mimeType?.toLowerCase() ?? '';
    final name = file.name.toLowerCase();
    return type.startsWith('video/') ||
        name.endsWith('.mp4') ||
        name.endsWith('.mov') ||
        name.endsWith('.webm');
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({required this.selected, required this.onChanged});

  final _CreateMode selected;
  final ValueChanged<_CreateMode>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SegmentedButton<_CreateMode>(
      segments: const [
        ButtonSegment(
          value: _CreateMode.post,
          icon: Icon(Icons.photo_library_outlined),
          label: Text('Post'),
        ),
        ButtonSegment(
          value: _CreateMode.reel,
          icon: Icon(Icons.movie_creation_outlined),
          label: Text('Reel'),
        ),
        ButtonSegment(
          value: _CreateMode.story,
          icon: Icon(Icons.add_a_photo_outlined),
          label: Text('Story'),
        ),
      ],
      selected: {selected},
      onSelectionChanged: onChanged == null
          ? null
          : (values) => onChanged!(values.first),
      showSelectedIcon: false,
      style: ButtonStyle(
        visualDensity: VisualDensity.comfortable,
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? colors.primaryContainer
              : colors.surface;
        }),
      ),
    );
  }
}

class _MediaPickerPanel extends StatelessWidget {
  const _MediaPickerPanel({
    required this.mode,
    required this.media,
    required this.onPick,
    required this.onRemove,
  });

  final _CreateMode mode;
  final List<XFile> media;
  final VoidCallback? onPick;
  final ValueChanged<int>? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hint = switch (mode) {
      _CreateMode.post => 'Add photos',
      _CreateMode.reel => 'Choose a video',
      _CreateMode.story => 'Choose a photo or video',
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                hint,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Spacer(),
              Text(
                mode == _CreateMode.post ? 'Up to 10' : '1 item',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (media.isEmpty)
            InkWell(
              onTap: onPick,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                height: 155,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colors.outlineVariant,
                    style: BorderStyle.solid,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      mode == _CreateMode.reel
                          ? Icons.video_call_outlined
                          : Icons.add_photo_alternate_outlined,
                      size: 34,
                      color: colors.primary,
                    ),
                    const SizedBox(height: 9),
                    Text(
                      'Choose from gallery',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Photos and videos stay on your device until you publish.',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                for (var index = 0; index < media.length; index++)
                  _SelectedMediaTile(
                    file: media[index],
                    onRemove: onRemove == null ? null : () => onRemove!(index),
                  ),
                if (mode == _CreateMode.post && media.length < 10)
                  InkWell(
                    onTap: onPick,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 94,
                      height: 96,
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.add_rounded, size: 28),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SelectedMediaTile extends StatelessWidget {
  const _SelectedMediaTile({required this.file, required this.onRemove});

  final XFile file;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final isVideo = _looksLikeVideo(file);
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: 94,
      height: 96,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (isVideo)
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF16233F),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.play_circle_outline_rounded,
                size: 35,
                color: Colors.white,
              ),
            )
          else
            FutureBuilder(
              future: file.readAsBytes(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return Container(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  );
                }
                return ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(snapshot.data!, fit: BoxFit.cover),
                );
              },
            ),
          Positioned(
            left: 4,
            right: 4,
            bottom: 4,
            child: Text(
              file.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.w800,
                shadows: [Shadow(color: Colors.black, blurRadius: 4)],
              ),
            ),
          ),
          Positioned(
            top: 3,
            right: 3,
            child: IconButton.filledTonal(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 25, height: 25),
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded, size: 15),
            ),
          ),
        ],
      ),
    );
  }

  bool _looksLikeVideo(XFile file) {
    final mime = file.mimeType?.toLowerCase() ?? '';
    final name = file.name.toLowerCase();
    return mime.startsWith('video/') ||
        name.endsWith('.mp4') ||
        name.endsWith('.mov') ||
        name.endsWith('.webm');
  }
}
