import 'dart:async';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:video_trimmer/video_trimmer.dart';

import '../../../app/layout/app_responsive.dart';
import '../../social/domain/social_models.dart';

class CreatorVideoEditorArgs {
  const CreatorVideoEditorArgs({
    required this.videoFile,
    this.captionTracks = const <SocialCaptionCue>[],
  });

  final XFile videoFile;
  final List<SocialCaptionCue> captionTracks;
}

class CreatorVideoEditResult {
  const CreatorVideoEditResult({
    required this.videoFile,
    required this.captionTracks,
  });

  final XFile videoFile;
  final List<SocialCaptionCue> captionTracks;
}

class CreatorVideoEditorScreen extends StatefulWidget {
  const CreatorVideoEditorScreen({required this.args, super.key});

  final CreatorVideoEditorArgs args;

  @override
  State<CreatorVideoEditorScreen> createState() =>
      _CreatorVideoEditorScreenState();
}

class _CreatorVideoEditorScreenState extends State<CreatorVideoEditorScreen> {
  final Trimmer _trimmer = Trimmer();
  final _startController = TextEditingController();
  final _endController = TextEditingController();
  final _captionController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _isPlaying = false;
  String? _loadError;
  int _durationMs = 0;
  double _startValue = 0;
  double _endValue = 0;
  int? _editingCueIndex;
  List<SocialCaptionCue> _captionTracks = const [];

  @override
  void initState() {
    super.initState();
    _captionTracks = List.of(widget.args.captionTracks);
    _loadVideo();
  }

  @override
  void dispose() {
    _startController.dispose();
    _endController.dispose();
    _captionController.dispose();
    _trimmer.dispose();
    super.dispose();
  }

  Future<void> _loadVideo() async {
    try {
      await _trimmer.loadVideo(videoPath: widget.args.videoFile.path);
      final controller = _trimmer.videoPlayerController;
      final duration = controller?.value.duration ?? Duration.zero;
      if (!mounted) return;
      setState(() {
        _durationMs = duration.inMilliseconds;
        _endValue = duration.inMilliseconds.toDouble();
        _endController.text = _seconds(duration.inMilliseconds);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError =
            'This video could not be opened by the editor. Choose another video and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 18, 12),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Back to Create',
                  onPressed: _saving ? null : () => context.pop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Edit Reel',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  onPressed: _loading || _saving || _loadError != null
                      ? null
                      : _applyEdits,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Apply'),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _loadError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.video_file_outlined,
                            size: 44,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(height: 12),
                          Text(_loadError!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: () => context.pop(),
                            child: const Text('Choose another video'),
                          ),
                        ],
                      ),
                    ),
                  )
                : AppResponsive.isDesktopWeb(context)
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 5,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 30),
                          children: [
                      Container(
                        height: 270,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: VideoViewer(trimmer: _trimmer),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Video timeline',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          Text(
                            '${_time(_startValue.round())} – ${_time(_endValue.round())}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      LayoutBuilder(
                        builder: (context, constraints) => TrimViewer(
                          trimmer: _trimmer,
                          viewerWidth: constraints.maxWidth,
                          viewerHeight: 66,
                          minVideoLength: const Duration(seconds: 1),
                          showDuration: true,
                          onChangeStart: (value) {
                            _startValue = value;
                            if (mounted) setState(() {});
                          },
                          onChangeEnd: (value) {
                            _endValue = value;
                            if (mounted) setState(() {});
                          },
                          onChangePlaybackState: (value) {
                            if (mounted) {
                              setState(() => _isPlaying = value);
                            }
                          },
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Drag the handles to trim your video.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                          ],
                        ),
                      ),
                      VerticalDivider(
                        width: 1,
                        color: colors.outlineVariant,
                      ),
                      Expanded(
                        flex: 6,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(22, 0, 22, 30),
                          children: [
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Timed subtitles',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          Text(
                            '${_captionTracks.length}/250 cues',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Set when each subtitle appears.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _buildCueForm(context),
                      const SizedBox(height: 12),
                      if (_captionTracks.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: colors.outlineVariant),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.subtitles_outlined,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'No subtitles yet. Your Reel can still be published without them.',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        for (
                          var index = 0;
                          index < _captionTracks.length;
                          index++
                        )
                          _cueTile(context, index),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _isPlaying
                            ? null
                            : () => _trimmer.videoPlaybackControl(
                                startValue: _startValue,
                                endValue: _endValue,
                              ),
                        icon: Icon(
                          _isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                        label: Text(
                          _isPlaying
                              ? 'Playing selected clip'
                              : 'Preview selection',
                        ),
                      ),                          ],
                        ),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 30),
                    children: [
                      Container(
                        height: 270,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: VideoViewer(trimmer: _trimmer),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Video timeline',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          Text(
                            '${_time(_startValue.round())} – ${_time(_endValue.round())}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      LayoutBuilder(
                        builder: (context, constraints) => TrimViewer(
                          trimmer: _trimmer,
                          viewerWidth: constraints.maxWidth,
                          viewerHeight: 66,
                          minVideoLength: const Duration(seconds: 1),
                          showDuration: true,
                          onChangeStart: (value) {
                            _startValue = value;
                            if (mounted) setState(() {});
                          },
                          onChangeEnd: (value) {
                            _endValue = value;
                            if (mounted) setState(() {});
                          },
                          onChangePlaybackState: (value) {
                            if (mounted) setState(() => _isPlaying = value);
                          },
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Drag the handles to trim your video.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Timed subtitles',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          Text(
                            '${_captionTracks.length}/250 cues',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Set when each subtitle appears.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _buildCueForm(context),
                      const SizedBox(height: 12),
                      if (_captionTracks.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: colors.outlineVariant),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.subtitles_outlined,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'No subtitles yet. Your Reel can still be published without them.',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        for (
                          var index = 0;
                          index < _captionTracks.length;
                          index++
                        )
                          _cueTile(context, index),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _isPlaying
                            ? null
                            : () => _trimmer.videoPlaybackControl(
                                startValue: _startValue,
                                endValue: _endValue,
                              ),
                        icon: Icon(
                          _isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                        label: Text(
                          _isPlaying
                              ? 'Playing selected clip'
                              : 'Preview selection',
                        ),
                      ),                    ],
                  ),
          ),
          if (_saving) const LinearProgressIndicator(),
        ],
      ),
    );
  }

  Widget _buildCueForm(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _startController,
                  enabled: !_saving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Start (seconds)',
                    hintText: '0.0',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _endController,
                  enabled: !_saving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'End (seconds)',
                    hintText: '2.5',
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _captionController,
            enabled: !_saving,
            maxLength: 300,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Subtitle text',
              hintText: 'Type what should appear on screen…',
              counterText: '',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (_editingCueIndex != null)
                TextButton(
                  onPressed: _saving ? null : _clearCueForm,
                  child: const Text('Cancel edit'),
                ),
              const Spacer(),
              FilledButton.icon(
                onPressed: _saving ? null : _saveCue,
                icon: Icon(
                  _editingCueIndex == null
                      ? Icons.add_rounded
                      : Icons.check_rounded,
                ),
                label: Text(
                  _editingCueIndex == null ? 'Add subtitle' : 'Update subtitle',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cueTile(BuildContext context, int index) {
    final cue = _captionTracks[index];
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 90,
            child: Text(
              '${_time(cue.startMs)} – ${_time(cue.endMs)}',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(cue.text)),
          IconButton(
            tooltip: 'Edit subtitle',
            onPressed: _saving ? null : () => _editCue(index),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.edit_outlined, size: 19),
          ),
          IconButton(
            tooltip: 'Delete subtitle',
            onPressed: _saving ? null : () => _deleteCue(index),
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 19,
              color: colors.error,
            ),
          ),
        ],
      ),
    );
  }

  void _saveCue() {
    final startSeconds = double.tryParse(_startController.text.trim());
    final endSeconds = double.tryParse(_endController.text.trim());
    final text = _captionController.text.trim();

    if (startSeconds == null ||
        endSeconds == null ||
        !startSeconds.isFinite ||
        !endSeconds.isFinite ||
        startSeconds < 0 ||
        endSeconds <= startSeconds ||
        text.isEmpty ||
        text.length > 300) {
      _message('Enter valid start/end seconds and subtitle text.');
      return;
    }

    final startMs = (startSeconds * 1000).round();
    final endMs = (endSeconds * 1000).round();
    if (endMs > _durationMs) {
      _message('Subtitle time must be within the source video.');
      return;
    }

    final candidate = SocialCaptionCue(
      startMs: startMs,
      endMs: endMs,
      text: text,
    );
    final updated = List<SocialCaptionCue>.of(_captionTracks);
    if (_editingCueIndex != null) {
      updated.removeAt(_editingCueIndex!);
    }
    if (updated.any(
      (cue) => candidate.startMs < cue.endMs && candidate.endMs > cue.startMs,
    )) {
      _message('Subtitle time ranges cannot overlap.');
      return;
    }
    updated.add(candidate);
    updated.sort((a, b) => a.startMs.compareTo(b.startMs));
    if (updated.length > 250) {
      _message('A Reel can contain up to 250 subtitle cues.');
      return;
    }

    setState(() {
      _captionTracks = updated;
      _clearCueForm();
    });
  }

  void _editCue(int index) {
    final cue = _captionTracks[index];
    setState(() {
      _editingCueIndex = index;
      _startController.text = _seconds(cue.startMs);
      _endController.text = _seconds(cue.endMs);
      _captionController.text = cue.text;
    });
  }

  void _deleteCue(int index) {
    setState(() {
      _captionTracks = List.of(_captionTracks)..removeAt(index);
      if (_editingCueIndex == index) {
        _clearCueForm();
      } else if (_editingCueIndex != null && _editingCueIndex! > index) {
        _editingCueIndex = _editingCueIndex! - 1;
      }
    });
  }

  void _clearCueForm() {
    _editingCueIndex = null;
    _startController.clear();
    _endController.clear();
    _captionController.clear();
  }

  Future<void> _applyEdits() async {
    if (_durationMs <= 0 ||
        _startValue < 0 ||
        _endValue <= _startValue ||
        _endValue > _durationMs) {
      _message('Choose a valid section of the video.');
      return;
    }
    if (_captionTracks.length > 250) {
      _message('A Reel can contain up to 250 subtitle cues.');
      return;
    }

    final startMs = _startValue.round();
    final endMs = _endValue.round();
    final clippedCues = SocialCaptionCue.trimToRange(
      _captionTracks,
      startMs: startMs,
      endMs: endMs,
    );

    setState(() => _saving = true);
    try {
      final wholeVideo = startMs == 0 && (endMs - _durationMs).abs() <= 1;
      XFile outputFile = widget.args.videoFile;
      if (!wholeVideo) {
        final completer = Completer<String?>();
        await _trimmer.saveTrimmedVideo(
          startValue: _startValue,
          endValue: _endValue,
          onSave: (path) {
            if (!completer.isCompleted) completer.complete(path);
          },
        );
        final outputPath = await completer.future;
        if (outputPath == null || outputPath.isEmpty) {
          throw StateError('Video trimming did not produce an output file.');
        }
        final normalizedOutputPath = outputPath.toLowerCase();
        final extension = normalizedOutputPath.endsWith('.mov')
            ? 'mov'
            : normalizedOutputPath.endsWith('.m4v')
            ? 'm4v'
            : 'mp4';
        outputFile = XFile(
          outputPath,
          name: 'hellodev_reel_trimmed.$extension',
          mimeType: extension == 'mov' ? 'video/quicktime' : 'video/mp4',
        );
      }

      if (!mounted) return;
      context.pop(
        CreatorVideoEditResult(
          videoFile: outputFile,
          captionTracks: clippedCues,
        ),
      );
    } catch (_) {
      _message('Could not apply these video edits. Please try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  static String _seconds(int milliseconds) =>
      (milliseconds / 1000).toStringAsFixed(2);

  static String _time(int milliseconds) {
    final duration = Duration(milliseconds: milliseconds);
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds.remainder(60);
    final centiseconds = (duration.inMilliseconds % 1000) ~/ 10;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}.'
        '${centiseconds.toString().padLeft(2, '0')}';
  }
}
