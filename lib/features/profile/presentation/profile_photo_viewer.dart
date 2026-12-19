import 'package:flutter/material.dart';

Future<void> showProfilePhotoPreview(
  BuildContext context, {
  required String? imageUrl,
  required String displayName,
}) {
  final hasPhoto = imageUrl != null && imageUrl.trim().isNotEmpty;
  final colors = Theme.of(context).colorScheme;

  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.72),
    builder: (dialogContext) => Dialog(
      backgroundColor: colors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Profile photo',
                    style: Theme.of(dialogContext).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close photo',
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipOval(
              child: SizedBox(
                width: 248,
                height: 248,
                child: hasPhoto
                    ? Image.network(
                        imageUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            _profilePhotoFallback(colors),
                      )
                    : _profilePhotoFallback(colors),
              ),
            ),
            const SizedBox(height: 17),
            Text(
              displayName,
              textAlign: TextAlign.center,
              style: Theme.of(dialogContext).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              hasPhoto ? 'HelloDev profile photo' : 'No profile photo added yet',
              style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _profilePhotoFallback(ColorScheme colors) {
  return ColoredBox(
    color: colors.surfaceContainerHighest,
    child: Center(
      child: Icon(
        Icons.person_rounded,
        size: 76,
        color: colors.onSurfaceVariant,
      ),
    ),
  );
}
