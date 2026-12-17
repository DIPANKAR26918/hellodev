import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/providers/supabase_client_provider.dart';
import '../data/notification_repository.dart';
import '../domain/social_notification.dart';
import '../application/social_providers.dart';
import 'social_widgets.dart';

final notificationRepositoryProvider =
    Provider<NotificationRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : NotificationRepository(client);
});

final notificationsProvider = FutureProvider<List<SocialNotification>>((ref) {
  final repository = ref.watch(notificationRepositoryProvider);
  if (repository == null) return Future.value(const []);
  return repository.fetchNotifications();
});

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsProvider);
    final repository = ref.watch(notificationRepositoryProvider);
    final colors = Theme.of(context).colorScheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 14),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Activity',
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.75,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: repository == null
                          ? null
                          : () async {
                              await repository.markAllRead();
                              ref.invalidate(notificationsProvider);
                            },
                      child: const Text('Mark all read'),
                    ),
                  ],
                ),
              ),
            ),
            notifications.when(
              loading: () => const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, stackTrace) => SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Text(
                    'Activity could not load. Pull down to refresh.',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.notifications_none_rounded,
                              color: colors.onSurfaceVariant,
                              size: 40,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'You are all caught up.',
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Follows, reactions and new conversations will appear here.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 30),
                  sliver: SliverList.separated(
                    itemCount: items.length,
                    separatorBuilder: (context, index) => Divider(
                      height: 1,
                      indent: 62,
                      color: colors.outlineVariant,
                    ),
                    itemBuilder: (context, index) => _NotificationTile(
                      notification: items[index],
                      onTap: () => _openNotification(
                        context,
                        ref,
                        items[index],
                      ),
                      onResolveFollowRequest: items[index].eventType == 'follow_request'
                          ? (accept) => _resolveFollowRequest(
                                context,
                                ref,
                                items[index],
                                accept: accept,
                              )
                          : null,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _resolveFollowRequest(
    BuildContext context,
    WidgetRef ref,
    SocialNotification notification, {
    required bool accept,
  }) async {
    final repository = ref.read(notificationRepositoryProvider);
    final requesterId = notification.actorId;
    if (repository == null || requesterId == null) return;

    try {
      await repository.resolveFollowRequest(
        requesterId: requesterId,
        accept: accept,
      );
      await repository.markRead(notification.id);
      ref.invalidate(notificationsProvider);
      ref.invalidate(homeFeedProvider(true));
      ref.invalidate(storiesProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              accept ? 'Follow request accepted.' : 'Follow request declined.',
            ),
          ),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update the follow request.')),
        );
      }
    }
  }

  Future<void> _openNotification(
    BuildContext context,
    WidgetRef ref,
    SocialNotification notification,
  ) async {
    final repository = ref.read(notificationRepositoryProvider);
    if (!notification.isRead && repository != null) {
      await repository.markRead(notification.id);
      ref.invalidate(notificationsProvider);
    }

    if (!context.mounted) return;
    switch (notification.entityType) {
      case 'conversation':
        final id = notification.entityId;
        if (id != null) context.go(AppRoutes.conversationPath(id));
        break;
      case 'post':
      case 'profile':
        context.go(AppRoutes.feed);
        break;
    }
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.notification,
    required this.onTap,
    this.onResolveFollowRequest,
  });

  final SocialNotification notification;
  final VoidCallback onTap;
  final ValueChanged<bool>? onResolveFollowRequest;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: notification.isRead
          ? Colors.transparent
          : colors.primaryContainer.withValues(alpha: 0.35),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 3),
          child: Column(
            children: [
              Row(
                children: [
                  AuthorAvatar(
                    name: notification.actorName,
                    imageUrl: notification.actorAvatarUrl,
                    radius: 21,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: RichText(
                      text: TextSpan(
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colors.onSurface,
                        ),
                        children: [
                          TextSpan(
                            text: notification.actorName,
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                          TextSpan(text: ' ${notification.description}'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    _notificationTime(notification.createdAt),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  if (!notification.isRead) ...[
                    const SizedBox(width: 8),
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ],
              ),
              if (onResolveFollowRequest != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(53, 8, 0, 2),
                  child: Row(
                    children: [
                      FilledButton(
                        onPressed: () => onResolveFollowRequest!(true),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('Accept'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () => onResolveFollowRequest!(false),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('Decline'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String _notificationTime(DateTime date) {
  final difference = DateTime.now().difference(date);
  if (difference.isNegative || difference.inMinutes < 1) return 'now';
  if (difference.inMinutes < 60) return '${difference.inMinutes}m';
  if (difference.inHours < 24) return '${difference.inHours}h';
  if (difference.inDays < 7) return '${difference.inDays}d';
  return '${date.day}/${date.month}';
}
