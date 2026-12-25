import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../app/layout/app_responsive.dart';

class ProfileAvatarCropScreen extends StatefulWidget {
  const ProfileAvatarCropScreen({required this.imageBytes, super.key});

  final Uint8List imageBytes;

  @override
  State<ProfileAvatarCropScreen> createState() =>
      _ProfileAvatarCropScreenState();
}

class _ProfileAvatarCropScreenState extends State<ProfileAvatarCropScreen> {
  ui.Image? _decodedImage;
  String? _decodeError;
  bool _saving = false;
  double _zoom = 1;
  double _viewportSize = 300;
  Offset _offset = Offset.zero;
  Offset _startOffset = Offset.zero;
  Offset _startFocalPoint = Offset.zero;
  double _startZoom = 1;

  @override
  void initState() {
    super.initState();
    _decodeSource();
  }

  Future<void> _decodeSource() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.imageBytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() => _decodedImage = frame.image);
    } catch (_) {
      if (mounted) {
        setState(() => _decodeError = 'This image could not be opened.');
      }
    }
  }

  @override
  void dispose() {
    _decodedImage?.dispose();
    super.dispose();
  }

  double _baseScale(double size) {
    final image = _decodedImage!;
    return math.max(
      size / image.width,
      size / image.height,
    ).toDouble();
  }

  Offset _clampOffset(Offset value, double zoom, double size) {
    final image = _decodedImage!;
    final scale = _baseScale(size) * zoom;
    final displayedWidth = (image.width * scale).toDouble();
    final displayedHeight = (image.height * scale).toDouble();
    final maxX = math.max(0.0, (displayedWidth - size) / 2);
    final maxY = math.max(0.0, (displayedHeight - size) / 2);
    return Offset(
      value.dx.clamp(-maxX, maxX).toDouble(),
      value.dy.clamp(-maxY, maxY).toDouble(),
    );
  }

  void _handleScaleStart(ScaleStartDetails details) {
    _startFocalPoint = details.focalPoint;
    _startOffset = _offset;
    _startZoom = _zoom;
  }

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    final nextZoom = (_startZoom * details.scale).clamp(1.0, 4.0).toDouble();
    final delta = details.focalPoint - _startFocalPoint;
    setState(() {
      _zoom = nextZoom;
      _offset = _clampOffset(_startOffset + delta, nextZoom, _viewportSize);
    });
  }

  Future<void> _saveCrop() async {
    final image = _decodedImage;
    if (image == null || _saving) return;
    setState(() => _saving = true);

    try {
      const outputSize = 512;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, _viewportSize, _viewportSize),
      );
      canvas.scale(outputSize / _viewportSize);

      final scale = _baseScale(_viewportSize) * _zoom;
      final displayedWidth = image.width.toDouble() * scale;
      final displayedHeight = image.height.toDouble() * scale;
      final destination = Rect.fromLTWH(
        (_viewportSize - displayedWidth) / 2 + _offset.dx,
        (_viewportSize - displayedHeight) / 2 + _offset.dy,
        displayedWidth,
        displayedHeight,
      );
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(
          0,
          0,
          image.width.toDouble(),
          image.height.toDouble(),
        ),
        destination,
        Paint()..filterQuality = FilterQuality.high,
      );

      final picture = recorder.endRecording();
      final croppedImage = await picture.toImage(outputSize, outputSize);
      final data = await croppedImage.toByteData(
        format: ui.ImageByteFormat.png,
      );
      croppedImage.dispose();
      picture.dispose();

      if (data == null) {
        throw StateError('Could not encode the cropped profile photo.');
      }
      if (!mounted) return;
      Navigator.of(context).pop(
        Uint8List.fromList(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not prepare this photo. Please try another.'),
        ),
      );
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Adjust your photo'),
        leading: IconButton(
          tooltip: 'Cancel',
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded),
        ),
        actions: [
          TextButton(
            onPressed: _decodedImage == null || _saving ? null : _saveCrop,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Done'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: _decodedImage == null
                    ? _decodeError != null
                        ? Padding(
                            padding: const EdgeInsets.all(28),
                            child: Text(
                              _decodeError!,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyLarge,
                            ),
                          )
                        : const CircularProgressIndicator()
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          _viewportSize = math.min(
                            AppResponsive.isDesktopWeb(context) ? 420.0 : 320.0,
                            constraints.maxWidth,
                          ).toDouble();
                          final image = _decodedImage!;
                          final scale = _baseScale(_viewportSize) * _zoom;
                          final width = (image.width * scale).toDouble();
                          final height = (image.height * scale).toDouble();
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onScaleStart: _handleScaleStart,
                                onScaleUpdate: _handleScaleUpdate,
                                child: Container(
                                  width: _viewportSize,
                                  height: _viewportSize,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: colors.primary,
                                      width: 2.2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.14,
                                        ),
                                        blurRadius: 24,
                                        offset: const Offset(0, 12),
                                      ),
                                    ],
                                  ),
                                  child: ClipOval(
                                    child: Stack(
                                      clipBehavior: Clip.hardEdge,
                                      children: [
                                        Positioned(
                                          left: (_viewportSize - width) / 2 +
                                              _offset.dx,
                                          top: (_viewportSize - height) / 2 +
                                              _offset.dy,
                                          width: width,
                                          height: height,
                                          child: Image.memory(
                                            widget.imageBytes,
                                            fit: BoxFit.fill,
                                            filterQuality: FilterQuality.high,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 28),
                              Text(
                                'Move your photo to choose what appears in your profile.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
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
            if (_decodedImage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 8, 28, 26),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.zoom_out_rounded,
                          size: 20,
                          color: colors.onSurfaceVariant,
                        ),
                        Expanded(
                          child: Slider(
                            value: _zoom,
                            min: 1,
                            max: 4,
                            onChanged: (value) {
                              setState(() {
                                _zoom = value;
                                _offset = _clampOffset(
                                  _offset,
                                  _zoom,
                                  _viewportSize,
                                );
                              });
                            },
                          ),
                        ),
                        Icon(
                          Icons.zoom_in_rounded,
                          size: 20,
                          color: colors.onSurfaceVariant,
                        ),
                      ],
                    ),
                    Text(
                      'Drag to reposition · Pinch or slide to zoom',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
