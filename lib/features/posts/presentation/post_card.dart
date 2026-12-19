import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/developer_post.dart';

class DeveloperPostCard extends StatelessWidget {
  const DeveloperPostCard({
    required this.post,
    required this.isOwnPost,
    this.onDelete,
    super.key,
  });

  final DeveloperPost post;
  final bool isOwnPost;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: colors.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(
              alpha: theme.brightness == Brightness.dark ? 0.28 : 0.025,
            ),
            blurRadius: 18,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(19, 18, 19, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _AuthorAvatar(
                  name: post.authorDisplayName,
                  imageUrl: post.authorAvatarUrl,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.authorDisplayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '@${post.authorUsername}  ·  ${_relativeTime(post.createdAt)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isOwnPost && onDelete != null)
                  PopupMenuButton<_PostAction>(
                    tooltip: 'Post options',
                    onSelected: (action) {
                      if (action == _PostAction.delete) onDelete!();
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: _PostAction.delete,
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline_rounded, size: 19),
                            SizedBox(width: 10),
                            Text('Delete post'),
                          ],
                        ),
                      ),
                    ],
                    icon: Icon(
                      Icons.more_horiz_rounded,
                      color: colors.onSurfaceVariant,
                    ),
                    padding: EdgeInsets.zero,
                  ),
              ],
            ),
            const SizedBox(height: 15),
            _PostTypeBadge(type: post.type),
            if (post.title != null && post.title!.isNotEmpty) ...[
              const SizedBox(height: 13),
              Text(
                post.title!,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  height: 1.23,
                ),
              ),
            ],
            const SizedBox(height: 9),
            SelectableText(
              post.body,
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.62,
                color: colors.onSurface,
                fontSize: 14,
              ),
            ),
            if (post.repositoryUrl != null || post.projectUrl != null) ...[
              const SizedBox(height: 17),
              if (post.repositoryUrl != null)
                _PostLink(
                  label: 'SOURCE CODE',
                  url: post.repositoryUrl!,
                  icon: Icons.code_rounded,
                ),
              if (post.repositoryUrl != null && post.projectUrl != null)
                const SizedBox(height: 8),
              if (post.projectUrl != null)
                _PostLink(
                  label: 'LIVE PROJECT',
                  url: post.projectUrl!,
                  icon: Icons.open_in_new_rounded,
                ),
            ],
            if (post.techStack.isNotEmpty) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(
                    Icons.layers_outlined,
                    size: 15,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'BUILT WITH',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.75,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final technology in post.techStack)
                    _TechnologyChip(label: technology),
                ],
              ),
            ],
            const SizedBox(height: 15),
            Divider(color: colors.outlineVariant.withValues(alpha: 0.8)),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  Icons.public_rounded,
                  size: 15,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  'Shared with the developer community',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _relativeTime(DateTime date) {
    final difference = DateTime.now().difference(date);
    if (difference.isNegative || difference.inMinutes < 1) return 'just now';
    if (difference.inMinutes < 60) return '${difference.inMinutes}m ago';
    if (difference.inHours < 24) return '${difference.inHours}h ago';
    if (difference.inDays < 7) return '${difference.inDays}d ago';

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}';
  }
}

enum _PostAction { delete }

class _PostTypeBadge extends StatelessWidget {
  const _PostTypeBadge({required this.type});

  final DeveloperPostType type;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final style = switch (type) {
      DeveloperPostType.buildLog => (
        isDark ? const Color(0xFF26385B) : const Color(0xFFEDF2FF),
        isDark ? const Color(0xFFB9CAFF) : const Color(0xFF3157C9),
      ),
      DeveloperPostType.projectShowcase => (
        isDark ? const Color(0xFF1F3A32) : const Color(0xFFE8F8F2),
        isDark ? const Color(0xFF9AE1C7) : const Color(0xFF13795B),
      ),
      DeveloperPostType.technicalDiscussion => (
        isDark ? const Color(0xFF49351F) : const Color(0xFFFFF3E4),
        isDark ? const Color(0xFFFFD39C) : const Color(0xFF9A5B13),
      ),
      DeveloperPostType.collaborationRequest => (
        isDark ? const Color(0xFF3B2D52) : const Color(0xFFF4EDFF),
        isDark ? const Color(0xFFD4BFFF) : const Color(0xFF7042B8),
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: style.$1,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_postTypeIcon(type), size: 14, color: style.$2),
          const SizedBox(width: 6),
          Text(
            type.label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: style.$2,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  IconData _postTypeIcon(DeveloperPostType type) {
    return switch (type) {
      DeveloperPostType.buildLog => Icons.terminal_rounded,
      DeveloperPostType.projectShowcase => Icons.rocket_launch_outlined,
      DeveloperPostType.technicalDiscussion => Icons.forum_outlined,
      DeveloperPostType.collaborationRequest => Icons.handshake_outlined,
    };
  }
}

class _AuthorAvatar extends StatelessWidget {
  const _AuthorAvatar({required this.name, required this.imageUrl});

  final String name;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? 'D' : name.trim()[0].toUpperCase();

    if (imageUrl != null && imageUrl!.isNotEmpty) {
      return ClipOval(
        child: SizedBox(
          width: 44,
          height: 44,
          child: Image.network(
            imageUrl!,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) =>
                _fallback(context, initial),
          ),
        ),
      );
    }

    return _fallback(context, initial);
  }

  Widget _fallback(BuildContext context, String initial) {
    return CircleAvatar(
      radius: 22,
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
      child: Text(initial, style: const TextStyle(fontWeight: FontWeight.w800)),
    );
  }
}

class _TechnologyChip extends StatelessWidget {
  const _TechnologyChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.onSurfaceVariant,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _PostLink extends StatelessWidget {
  const _PostLink({required this.label, required this.url, required this.icon});

  final String label;
  final String url;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Material(
      color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () async {
          await Clipboard.setData(ClipboardData(text: url));
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Link copied to clipboard.')),
          );
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: icon == Icons.code_rounded
                    ? Image.asset(
                        'assets/icons/code.webp',
                        width: 19,
                        height: 19,
                        fit: BoxFit.contain,
                      )
                    : Icon(icon, size: 18, color: colors.onPrimaryContainer),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.65,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      url,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.copy_rounded,
                size: 16,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
