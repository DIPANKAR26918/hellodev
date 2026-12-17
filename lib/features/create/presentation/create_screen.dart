import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/router/app_routes.dart';
import '../../social/application/social_providers.dart';

enum _CreateMode { post, reel, story }

class CreateScreen extends ConsumerStatefulWidget {
  const CreateScreen({super.key});

  @override
  ConsumerState<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends ConsumerState<CreateScreen> {
  final _captionController = TextEditingController();
  final _picker = ImagePicker();
  List<XFile> _media = const [];
  _CreateMode _mode = _CreateMode.post;
  bool _modeFromRouteResolved = false;
  bool _publishing = false;
  double _progress = 0;

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_modeFromRouteResolved) {
      final requestedMode = GoRouterState.of(context).uri.queryParameters['mode'];
      _mode = switch (requestedMode) {
        'reel' => _CreateMode.reel,
        'story' => _CreateMode.story,
        _ => _CreateMode.post,
      };
      _modeFromRouteResolved = true;
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 38),
            children: [
              Text(
                'Create',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.8,
                ),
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
              const SizedBox(height: 18),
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
                      'Explain the demo, the tool or the engineering idea behind this reel.',
                    _CreateMode.story => 'A short thought for the next 24 hours.',
                  },
                  alignLabelWithHint: true,
                ),
              ),
              if (_publishing) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(value: _progress == 0 ? null : _progress),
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
                          _CreateMode.reel => 'Publish reel',
                          _CreateMode.story => 'Share story',
                        },
                ),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
              ),
              const SizedBox(height: 11),
              Text(
                _mode == _CreateMode.story
                    ? 'Stories disappear from the active story rail after 24 hours.'
                    : 'Your media is stored privately. HelloDev generates short-lived viewing links for people allowed to see it.',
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
          if (!mounted || files.isEmpty) {\n            return;\n          }
          setState(() => _media = files);
          break;
        case _CreateMode.reel:
          final file = await _picker.pickVideo(source: ImageSource.gallery);
          if (!mounted || file == null) {\n            return;\n          }
          setState(() => _media = [file]);
          break;
        case _CreateMode.story:
          final file = await _picker.pickMedia();
          if (!mounted || file == null) {\n            return;\n          }
          setState(() => _media = [file]);
          break;
      }
    } catch (error) {
      if (mounted) _showMessage('Could not open media picker. Please try again.');
    }
  }

  void _removeMedia(int index) {
    setState(() {
      final next = [..._media]..removeAt(index);
      _media = next;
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
      _showMessage('A reel needs one video file.');
      return;
    }
    if (_mode == _CreateMode.post &&
        _media.any(_isVideo)) {
      _showMessage('Use the Reel option to publish a video.');
      return;
    }
    if (_mode == _CreateMode.story && _media.length != 1) {
      _showMessage('A story can contain one photo or video.');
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
          onProgress: (value) {
            if (mounted) setState(() => _progress = value);
          },
        );
        ref.invalidate(homeFeedProvider(false));
        ref.invalidate(homeFeedProvider(true));
        ref.invalidate(reelsFeedProvider);
        ref.invalidate(popularReelsProvider);
      }
      if (!mounted) {\n        return;\n      }
      _captionController.clear();
      setState(() => _media = const []);
      _showMessage(
        _mode == _CreateMode.story
            ? 'Your story is live for the next 24 hours.'
            : 'Your update has been published.',
      );
      context.go(AppRoutes.feed);
    } catch (error) {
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

  bool _isVideo(XFile file) {
    final type = file.mimeType?.toLowerCase() ?? '';
    final name = file.name.toLowerCase();
    return type.startsWith('video/') ||
        name.endsWith('.mp4') ||
        name.endsWith('.mov') ||
        name.endsWith('.webm');
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({
    required this.selected,
    required this.onChanged,
  });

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
  const _SelectedMediaTile({
    required this.file,
    required this.onRemove,
  });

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
                  child: Image.memory(
                    snapshot.data!,
                    fit: BoxFit.cover,
                  ),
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
