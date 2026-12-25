import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../app/layout/app_responsive.dart';


import '../../../app/layout/app_adaptive_modal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/notifications/push_notification_service.dart';
import '../../../core/permissions/app_permission_service.dart';
import '../../../core/widgets/quiet_send_button.dart';
import '../../social/application/social_providers.dart';
import '../../social/domain/social_models.dart';
import '../application/messaging_providers.dart';
import '../data/messaging_repository.dart';
import '../domain/chat_models.dart';
import 'chat_video_controller.dart';

class ConversationScreen extends ConsumerStatefulWidget {
  const ConversationScreen({required this.conversationId, super.key});

  final String conversationId;

  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _picker = ImagePicker();

  Timer? _typingTimer;
  String? _lastReadMessageId;
  bool _initialReadAcknowledged = false;
  bool _sending = false;
  bool _pickingAttachment = false;
  bool _typingAnnounced = false;
  final Set<String> _reactingMessageIds = <String>{};

  @override
  void dispose() {
    _typingTimer?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final messagesProvider = conversationMessagesProvider(
      widget.conversationId,
    );
    final messages = ref.watch(messagesProvider);
    final conversations = ref.watch(conversationsProvider);
    final encryptionAvailability = ref.watch(
      conversationEncryptionAvailabilityProvider(widget.conversationId),
    );
    final typingSession = ref.watch(
      chatTypingSessionProvider(widget.conversationId),
    );
    final repository = ref.watch(messagingRepositoryProvider);
    final userId = repository?.currentUserId;
    final colors = Theme.of(context).colorScheme;

    ChatConversation? conversation;
    for (final item
        in conversations.asData?.value ?? const <ChatConversation>[]) {
      if (item.id == widget.conversationId) {
        conversation = item;
        break;
      }
    }

    ChatParticipant? directOtherMember;
    if (conversation?.isGroup == false) {
      for (final member in conversation!.members) {
        if (member.userId != userId) {
          directOtherMember = member;
          break;
        }
      }
    }

    ref.listen(messagesProvider, (previous, next) {
      final items = next.asData?.value;
      if (items == null || userId == null) return;

      final isFirstMessageSnapshot = !_initialReadAcknowledged;
      if (isFirstMessageSnapshot) {
        _initialReadAcknowledged = true;
        // Acknowledge older unread messages too, even when they fall outside
        // the current 200-message history page.
        unawaited(_markMessagesRead(repository));
      }

      final incomingIds = items
          .where((message) => message.senderId != userId)
          .map((message) => message.id)
          .toList(growable: false);
      if (incomingIds.isEmpty || incomingIds.last == _lastReadMessageId) {
        return;
      }

      _lastReadMessageId = incomingIds.last;
      if (!isFirstMessageSnapshot) {
        unawaited(_markMessagesRead(repository));
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToBottom();
      });
    });

    final conversationThread = Column(
      children: [
        _ConversationHeader(
          conversation: conversation,
          isMuted: conversation?.isMuted ?? false,
          onGroupSettings: conversation?.isGroup == true
              ? () => _openGroupSettings(conversation!, userId)
              : null,
          onMute: _showMuteOptions,
          onBlock: directOtherMember == null
              ? null
              : () => _blockDeveloper(directOtherMember!),
        ),
        _EncryptionNotice(status: encryptionAvailability),
        Expanded(
          child: messages.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stackTrace) => _ChatErrorState(
              onRetry: () => ref.invalidate(messagesProvider),
            ),
            data: (items) {
              if (items.isEmpty) {
                return const _ChatEmptyState();
              }
              return ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final message = items[index];
                  return _MessageBubble(
                    message: message,
                    isOwn: message.senderId == userId,
                    showSender: conversation?.isGroup ?? false,
                    onReact: (reaction) => _react(message.id, reaction),
                    onReport: (reason) => _report(message.id, reason),
                    onDeleteForMe: () => _deleteForMe(message.id),
                    onDeleteForEveryone: () =>
                        _deleteForEveryone(message.id),
                  );
                },
              );
            },
          ),
        ),
        StreamBuilder<Set<String>>(
          stream: typingSession?.stream,
          initialData: const {},
          builder: (context, snapshot) {
            final typingIds = snapshot.data ?? const <String>{};
            if (typingIds.isEmpty) return const SizedBox.shrink();
            final names =
                conversation?.members
                    .where((member) => typingIds.contains(member.userId))
                    .map((member) => member.displayName)
                    .toList(growable: false) ??
                const <String>[];
            final label = names.isEmpty
                ? 'Someone is typing…'
                : names.length == 1
                ? '${names.first} is typing…'
                : '${names.take(2).join(', ')} are typing…';
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(18, 7, 18, 5),
              color: colors.surface,
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            );
          },
        ),
        _MessageComposer(
          controller: _controller,
          sending: _sending || _pickingAttachment,
          onChanged: _handleTyping,
          onSend: _send,
          onAttach: _sendAttachment,
        ),
      ],
    );

    if (!AppResponsive.isDesktopWeb(context)) return conversationThread;

    return Row(
      children: [
        Expanded(child: conversationThread),
        SizedBox(
          width: 292,
          child: _ConversationDetailsPanel(
            conversation: conversation,
            currentUserId: userId,
          ),
        ),
      ],
    );
  }

  Future<void> _markMessagesRead(
    MessagingRepository? repository,
  ) async {
    if (repository == null) return;
    try {
      await repository.markConversationRead(widget.conversationId);
      ref.invalidate(conversationsProvider);
    } catch (_) {
      // A transient receipts failure must not interrupt an open conversation.
    }
  }

  void _handleTyping(String value) {
    if (value.trim().isEmpty) {
      _stopTyping();
      return;
    }

    if (!_typingAnnounced) {
      _typingAnnounced = true;
      unawaited(
        ref
                .read(chatTypingSessionProvider(widget.conversationId))
                ?.setTyping(true) ??
            Future<void>.value(),
      );
    }

    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(milliseconds: 1400), _stopTyping);
  }

  void _stopTyping() {
    _typingTimer?.cancel();
    if (!_typingAnnounced) return;
    _typingAnnounced = false;
    unawaited(
      ref
              .read(chatTypingSessionProvider(widget.conversationId))
              ?.setTyping(false) ??
          Future<void>.value(),
    );
  }

  Future<void> _send() async {
    final body = _controller.text.trim();
    if (body.isEmpty || _sending) return;

    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;

    _stopTyping();
    setState(() => _sending = true);
    try {
      // Notifications are optional. A permission plugin or settings error
      // must never prevent the actual message from being sent.
      try {
        final notificationsGranted =
            await PushNotificationService.requestPermissionForMessageSend();
        if (!notificationsGranted && mounted) {
          final openSettings = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('Turn on message notifications'),
              content: const Text(
                'HelloDev can still send this message, but notifications are off. '
                'Open Settings → Apps → HelloDev → Notifications to receive replies '
                'when you leave the conversation.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Not now'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('Open settings'),
                ),
              ],
            ),
          );
          if (openSettings == true) {
            await AppPermissionService.openAppSettings();
          }
        }
      } catch (_) {
        // Best-effort prompt only; continue with message delivery.
      }
      if (!mounted) return;

      final encrypted = await repository.sendTextMessage(
        conversationId: widget.conversationId,
        body: body,
      );
      _controller.clear();
      ref.invalidate(conversationsProvider);
      ref.invalidate(
        conversationEncryptionAvailabilityProvider(widget.conversationId),
      );
      if (!encrypted) {
        _showMessage(
          'Sent without end-to-end encryption. Everyone must update HelloDev to enable secure chat.',
        );
      }
    } catch (error) {
      _showMessage(_friendlyE2eeError(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _friendlyE2eeError(Object error) {
    final raw = error.toString().toLowerCase();
    if (raw.contains('no active encrypted messaging devices') ||
        raw.contains('every conversation member needs an active encrypted messaging device') ||
        raw.contains('register this installation for encrypted messaging first') ||
        raw.contains('no active device') ||
        raw.contains('not registered in this conversation')) {
      return 'Secure chat is not ready for everyone yet. Ask each participant to open HelloDev once so their encrypted device keys can register, then try again.';
    }
    if (raw.contains('post-quantum pre-keys') ||
        raw.contains('pre-key') ||
        raw.contains('prekey')) {
      return 'A participant’s secure keys need refreshing. Ask them to open HelloDev and keep the app updated, then try again.';
    }
    return _friendlyChatError(error);
  }

  Future<void> _sendAttachment() async {
    if (_sending || _pickingAttachment) return;

    XFile? file;
    setState(() => _pickingAttachment = true);
    try {
      file = await _picker.pickMedia(imageQuality: 88);
    } catch (_) {
      _showMessage('Could not open the media picker. Try again.');
      return;
    } finally {
      if (mounted) setState(() => _pickingAttachment = false);
    }
    if (file == null || !mounted) return;

    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;

    _stopTyping();
    setState(() => _sending = true);
    try {
      final encrypted = await repository.sendMediaMessage(
        conversationId: widget.conversationId,
        file: file,
      );
      ref.invalidate(conversationsProvider);
      ref.invalidate(
        conversationEncryptionAvailabilityProvider(widget.conversationId),
      );
      if (!encrypted) {
        _showMessage(
          'Attachment sent without end-to-end encryption. Everyone must update HelloDev to enable secure chat.',
        );
      }
    } catch (error) {
      _showMessage(_friendlyChatError(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _react(String messageId, String reaction) async {
    if (!_reactingMessageIds.add(messageId)) return;
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) {
      _reactingMessageIds.remove(messageId);
      return;
    }
    try {
      await repository.toggleMessageReaction(
        messageId: messageId,
        reaction: reaction,
      );
    } catch (error) {
      _showMessage(_friendlyChatError(error));
    } finally {
      _reactingMessageIds.remove(messageId);
    }
  }

  Future<void> _report(String messageId, String reason) async {
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    try {
      await repository.reportMessage(messageId: messageId, reason: reason);
      _showMessage('Thanks. The message has been reported.');
    } catch (error) {
      _showMessage(_friendlyChatError(error));
    }
  }

  Future<bool> _confirmChatAction({
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _deleteForMe(String messageId) async {
    final confirmed = await _confirmChatAction(
      title: 'Delete this message for you?',
      message: 'It will disappear from this account only.',
      confirmLabel: 'Delete for me',
    );
    if (!confirmed) return;

    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    try {
      await repository.deleteMessageForMe(messageId);
      ref.invalidate(conversationsProvider);
    } catch (error) {
      _showMessage(_friendlyChatError(error));
    }
  }

  Future<void> _deleteForEveryone(String messageId) async {
    final confirmed = await _confirmChatAction(
      title: 'Delete for everyone?',
      message: 'This removes the message and its attachment for all members.',
      confirmLabel: 'Delete for everyone',
    );
    if (!confirmed) return;

    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    try {
      await repository.deleteMessageForEveryone(messageId);
      ref.invalidate(conversationsProvider);
    } catch (error) {
      _showMessage(_friendlyChatError(error));
    }
  }

  Future<void> _blockDeveloper(ChatParticipant member) async {
    final confirmed = await _confirmChatAction(
      title: 'Block @${member.username}?',
      message:
          'They will no longer be able to start or continue a direct chat with you. '
          'Your existing direct-message history will be hidden while the block is active.',
      confirmLabel: 'Block developer',
    );
    if (!confirmed) return;

    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    try {
      await repository.blockUser(member.userId);
      ref.invalidate(conversationsProvider);
      if (mounted) context.go(AppRoutes.inbox);
    } catch (error) {
      _showMessage(_friendlyChatError(error));
    }
  }

  Future<void> _showMuteOptions() async {
    final choice = await AppAdaptiveModal.show<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('Unmute conversation'),
              leading: const Icon(Icons.notifications_active_outlined),
              onTap: () => Navigator.pop(sheetContext, 'unmute'),
            ),
            ListTile(
              title: const Text('Mute for 1 hour'),
              leading: const Icon(Icons.notifications_off_outlined),
              onTap: () => Navigator.pop(sheetContext, '1h'),
            ),
            ListTile(
              title: const Text('Mute for 8 hours'),
              leading: const Icon(Icons.do_not_disturb_on_outlined),
              onTap: () => Navigator.pop(sheetContext, '8h'),
            ),
            ListTile(
              title: const Text('Mute for 1 week'),
              leading: const Icon(Icons.notifications_paused_outlined),
              onTap: () => Navigator.pop(sheetContext, '7d'),
            ),
            ListTile(
              title: const Text('Mute indefinitely'),
              leading: const Icon(Icons.notifications_off_rounded),
              onTap: () => Navigator.pop(sheetContext, 'forever'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == null) return;

    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    final now = DateTime.now();
    final mutedUntil = switch (choice) {
      '1h' => now.add(const Duration(hours: 1)),
      '8h' => now.add(const Duration(hours: 8)),
      '7d' => now.add(const Duration(days: 7)),
      'forever' => DateTime.utc(2099, 1, 1),
      _ => null,
    };

    try {
      await repository.muteConversation(
        widget.conversationId,
        mutedUntil: mutedUntil,
      );
      ref.invalidate(conversationsProvider);
      _showMessage(
        mutedUntil == null
            ? 'Conversation unmuted.'
            : 'Conversation notifications muted.',
      );
    } catch (error) {
      _showMessage(_friendlyChatError(error));
    }
  }

  Future<void> _openGroupSettings(
    ChatConversation conversation,
    String? userId,
  ) async {
    if (userId == null) return;
    final left = await AppAdaptiveModal.show<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _GroupManagementSheet(
        conversation: conversation,
        currentUserId: userId,
      ),
    );
    if (left == true && mounted) {
      context.go(AppRoutes.inbox);
    }
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _friendlyChatError(Object error) {
    final text = error.toString();
    if (text.contains('End-to-end encrypted sending is currently supported')) {
      return 'Open HelloDev on Android or iOS to send encrypted messages. Web sending stays disabled until secure browser storage is ready.';
    }
    if (text.contains('identity key') && text.contains('changed')) {
      return 'This developer’s security key changed. Verify their identity before sending messages.';
    }
    if (text.contains('unavailable for direct messages') ||
        text.contains('Conversation is not available')) {
      return 'This direct conversation is no longer available.';
    }
    if (text.contains('sending messages too quickly')) {
      return 'You are sending messages too quickly. Please wait a moment.';
    }
    if (text.contains('file size') || text.contains('Payload too large')) {
      return 'This file is too large. Choose a smaller image or video.';
    }
    if (text.contains('not supported')) {
      return 'This file format is not supported.';
    }
    return 'That action could not be completed. Please try again.';
  }
}

class _ConversationHeader extends StatelessWidget {
  const _ConversationHeader({
    required this.conversation,
    required this.isMuted,
    required this.onGroupSettings,
    required this.onMute,
    required this.onBlock,
  });

  final ChatConversation? conversation;
  final bool isMuted;
  final VoidCallback? onGroupSettings;
  final VoidCallback onMute;
  final VoidCallback? onBlock;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final title = conversation?.title ?? 'Conversation';
    final subtitle = conversation?.isGroup == true
        ? '${conversation!.members.length} members'
        : null;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: colors.primaryContainer,
            foregroundColor: colors.onPrimaryContainer,
            child: Icon(
              conversation?.isGroup == true
                  ? Icons.groups_rounded
                  : Icons.person_outline_rounded,
              size: 20,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onGroupSettings != null)
            IconButton(
              tooltip: 'Group settings',
              onPressed: onGroupSettings,
              icon: const Icon(Icons.group_outlined),
            ),
          if (onBlock != null)
            IconButton(
              tooltip: 'Block developer',
              onPressed: onBlock,
              icon: const Icon(Icons.block_outlined),
            ),
          IconButton(
            tooltip: isMuted ? 'Manage notifications' : 'Mute conversation',
            onPressed: onMute,
            icon: Icon(
              isMuted
                  ? Icons.notifications_off_outlined
                  : Icons.notifications_none_rounded,
            ),
          ),
        ],
      ),
    );
  }
}

class _EncryptionNotice extends StatelessWidget {
  const _EncryptionNotice({required this.status});

  final AsyncValue<bool> status;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final ready = status.asData?.value;
    final checking = ready == null && status.isLoading;
    final hasError = status.hasError;
    final encrypted = ready == true;
    final message = checking
        ? 'Checking secure chat status…'
        : hasError
        ? 'Could not verify secure chat. Try again before sending.'
        : encrypted
        ? 'End-to-end encryption is active for every participant'
        : 'A participant needs to update HelloDev. Messages will send without end-to-end encryption until everyone is updated.';
    final icon = checking
        ? Icons.lock_clock_outlined
        : encrypted
        ? Icons.lock_outline_rounded
        : Icons.lock_open_rounded;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      color: encrypted || checking
          ? colors.surfaceContainerLow
          : colors.errorContainer.withValues(alpha: .55),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 14,
            color: encrypted || checking
                ? colors.onSurfaceVariant
                : colors.onErrorContainer,
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: encrypted || checking
                    ? colors.onSurfaceVariant
                    : colors.onErrorContainer,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConversationDetailsPanel extends StatelessWidget {
  const _ConversationDetailsPanel({
    required this.conversation,
    required this.currentUserId,
  });

  final ChatConversation? conversation;
  final String? currentUserId;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final members = conversation?.members ?? const <ChatParticipant>[];
    final otherMembers = members
        .where((member) => member.userId != currentUserId)
        .toList(growable: false);

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(left: BorderSide(color: colors.outlineVariant)),
      ),
      padding: const EdgeInsets.fromLTRB(18, 24, 18, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CONVERSATION',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w900,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            conversation?.title ?? 'Conversation',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Icon(Icons.lock_outline_rounded, color: colors.primary, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Private conversation',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Messages are available only to members of this conversation.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 25),
          Row(
            children: [
              Text(
                'People',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Spacer(),
              Text(
                members.length.toString(),
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final member in otherMembers)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: colors.primaryContainer,
                    foregroundColor: colors.onPrimaryContainer,
                    backgroundImage: member.avatarUrl == null ||
                            member.avatarUrl!.isEmpty
                        ? null
                        : NetworkImage(member.avatarUrl!),
                    child: member.avatarUrl == null || member.avatarUrl!.isEmpty
                        ? Text(
                            member.displayName.isEmpty
                                ? '?'
                                : member.displayName[0].toUpperCase(),
                          )
                        : null,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      member.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const Spacer(),
        ],
      ),
    );
  }
}

class _MessageComposer extends StatelessWidget {
  const _MessageComposer({
    required this.controller,
    required this.sending,
    required this.onChanged,
    required this.onSend,
    required this.onAttach,
  });

  final TextEditingController controller;
  final bool sending;
  final ValueChanged<String> onChanged;
  final VoidCallback onSend;
  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.fromLTRB(
        12,
        9,
        12,
        9 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          IconButton(
            tooltip: 'Attach photo or video',
            onPressed: sending ? null : onAttach,
            icon: const Icon(Icons.attach_file_rounded),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 5,
              maxLength: 4000,
              textCapitalization: TextCapitalization.sentences,
              onChanged: onChanged,
              decoration: const InputDecoration(
                counterText: '',
                hintText: 'Message…',
                isDense: true,
              ),
              onSubmitted: (_) => onSend(),
            ),
          ),
          const SizedBox(width: 8),
          QuietSendButton(
            tooltip: 'Send message',
            busy: sending,
            onPressed: onSend,
            icon: Icons.send_outlined,
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.isOwn,
    required this.showSender,
    required this.onReact,
    required this.onReport,
    required this.onDeleteForMe,
    required this.onDeleteForEveryone,
  });

  static const _reactions = ['👍', '❤️', '😂', '🔥', '🎉', '👀'];

  final ChatMessage message;
  final bool isOwn;
  final bool showSender;
  final ValueChanged<String> onReact;
  final ValueChanged<String> onReport;
  final VoidCallback onDeleteForMe;
  final VoidCallback onDeleteForEveryone;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final background = isOwn ? colors.primary : colors.surfaceContainerHighest;
    final foreground = isOwn ? colors.onPrimary : colors.onSurface;

    return Align(
      alignment: isOwn ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 13),
          child: Column(
            crossAxisAlignment: isOwn
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (showSender && !isOwn)
                Padding(
                  padding: const EdgeInsets.only(left: 10, bottom: 4),
                  child: Text(
                    message.senderDisplayName,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              Container(
                padding: const EdgeInsets.fromLTRB(13, 10, 13, 8),
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(17),
                    topRight: const Radius.circular(17),
                    bottomLeft: Radius.circular(isOwn ? 17 : 5),
                    bottomRight: Radius.circular(isOwn ? 5 : 17),
                  ),
                  border: isOwn
                      ? null
                      : Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (message.hasMedia && !message.isDeleted) ...[
                      _ChatMediaPreview(
                        key: ValueKey(message.id),
                        url: message.mediaUrl,
                        bytes: message.mediaBytes,
                        localPath: message.mediaLocalPath,
                        isVideo: message.messageType == 'video',
                      ),
                      if (message.body.isNotEmpty) const SizedBox(height: 8),
                    ],
                    if (message.body.isNotEmpty || !message.hasMedia)
                      Text(
                        message.isDeleted
                            ? 'Message deleted'
                            : message.body.isEmpty
                            ? 'Attachment unavailable'
                            : message.body,
                        style: TextStyle(
                          color: foreground.withValues(
                            alpha: message.isDeleted ? 0.65 : 1,
                          ),
                          height: 1.4,
                          fontStyle: message.isDeleted
                              ? FontStyle.italic
                              : FontStyle.normal,
                        ),
                      ),
                    const SizedBox(height: 5),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _messageTime(message.createdAt),
                          style: TextStyle(
                            color: foreground.withValues(alpha: 0.68),
                            fontSize: 9,
                          ),
                        ),
                        if (message.isEncrypted) ...[
                          const SizedBox(width: 4),
                          Tooltip(
                            message: 'End-to-end encrypted',
                            child: Icon(
                              Icons.lock_outline_rounded,
                              size: 11,
                              color: foreground.withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                        if (isOwn && message.recipientCount > 0) ...[
                          const SizedBox(width: 5),
                          Icon(
                            message.readCount > 0
                                ? Icons.done_all_rounded
                                : message.deliveredCount > 0
                                ? Icons.done_all_rounded
                                : Icons.done_rounded,
                            size: 13,
                            color: foreground.withValues(
                              alpha: message.readCount > 0 ? 1 : 0.65,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            message.readCount > 0
                                ? 'Seen ${message.readCount}/${message.recipientCount}'
                                : message.deliveredCount > 0
                                ? 'Delivered ${message.deliveredCount}/${message.recipientCount}'
                                : 'Sent',
                            style: TextStyle(
                              color: foreground.withValues(alpha: 0.7),
                              fontSize: 9,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                      for (final entry in message.reactionCounts.entries)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => onReact(entry.key),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: message.myReaction == entry.key
                                    ? colors.primaryContainer
                                    : colors.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: message.myReaction == entry.key
                                      ? colors.primary
                                      : colors.outlineVariant,
                                ),
                              ),
                              child: Text(
                                '${entry.key} ${entry.value}',
                                style: theme.textTheme.labelSmall,
                              ),
                            ),
                          ),
                        ),
                      if (!message.isDeleted)
                        PopupMenuButton<String>(
                          tooltip: 'React to message',
                          padding: EdgeInsets.zero,
                          iconSize: 19,
                          icon: Icon(
                            Icons.add_reaction_outlined,
                            color: colors.onSurfaceVariant,
                          ),
                          onSelected: onReact,
                          itemBuilder: (context) => [
                            for (final reaction in _reactions)
                              PopupMenuItem(
                                value: reaction,
                                child: Text(reaction),
                              ),
                          ],
                        ),
                      PopupMenuButton<String>(
                        tooltip: 'Message options',
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        icon: Icon(
                          Icons.more_horiz_rounded,
                          color: colors.onSurfaceVariant,
                        ),
                        onSelected: (action) {
                          if (action == 'delete_for_me') {
                            onDeleteForMe();
                            return;
                          }
                          if (action == 'delete_for_everyone') {
                            onDeleteForEveryone();
                            return;
                          }
                          onReport(action);
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'delete_for_me',
                            child: Text('Delete for me'),
                          ),
                          if (isOwn && !message.isDeleted)
                            const PopupMenuItem(
                              value: 'delete_for_everyone',
                              child: Text('Delete for everyone'),
                            ),
                          if (!isOwn && !message.isDeleted) ...[
                            const PopupMenuDivider(),
                            const PopupMenuItem(
                              value: 'spam',
                              child: Text('Report spam'),
                            ),
                            const PopupMenuItem(
                              value: 'harassment',
                              child: Text('Report harassment'),
                            ),
                            const PopupMenuItem(
                              value: 'hate',
                              child: Text('Report hate'),
                            ),
                            const PopupMenuItem(
                              value: 'other',
                              child: Text('Other issue'),
                            ),
                          ],
                        ],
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

class _ChatMediaPreview extends StatelessWidget {
  const _ChatMediaPreview({
    super.key,
    required this.url,
    required this.bytes,
    required this.localPath,
    required this.isVideo,
  });

  final String? url;
  final Uint8List? bytes;
  final String? localPath;
  final bool isVideo;

  @override
  Widget build(BuildContext context) {
    if (isVideo) {
      if (localPath == null && url == null) return _mediaUnavailable(context);
      return _ChatVideoPreview(url: url, localPath: localPath);
    }

    if (bytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(
          bytes!,
          width: 240,
          height: 220,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) =>
              _mediaUnavailable(context),
        ),
      );
    }

    if (url == null) return _mediaUnavailable(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        url!,
        width: 240,
        height: 220,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) =>
            _mediaUnavailable(context),
      ),
    );
  }

  Widget _mediaUnavailable(BuildContext context) {
    return Container(
      width: 240,
      height: 90,
      alignment: Alignment.center,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Text('Media unavailable'),
    );
  }
}

class _ChatVideoPreview extends StatefulWidget {
  const _ChatVideoPreview({required this.url, required this.localPath});

  final String? url;
  final String? localPath;

  @override
  State<_ChatVideoPreview> createState() => _ChatVideoPreviewState();
}

class _ChatVideoPreviewState extends State<_ChatVideoPreview> {
  late final VideoPlayerController _controller;
  late final Future<void> _initialization;

  @override
  void initState() {
    super.initState();
    final localPath = widget.localPath;
    _controller = createChatVideoController(
      url: widget.url,
      localPath: localPath,
    );
    _initialization = _controller.initialize();
  }

  @override
  void dispose() {
    final localPath = widget.localPath;
    unawaited(
      _controller.dispose().then((_) async {
        if (localPath != null) {
          await deleteChatVideoFile(localPath);
        }
      }),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _initialization,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const SizedBox(
            width: 240,
            height: 120,
            child: Center(child: Text('Video could not be loaded')),
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            width: 240,
            height: 120,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 240,
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _controller.value.isPlaying
                      ? _controller.pause()
                      : _controller.play();
                });
              },
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AspectRatio(
                    aspectRatio: _controller.value.aspectRatio,
                    child: VideoPlayer(_controller),
                  ),
                  if (!_controller.value.isPlaying)
                    Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GroupManagementSheet extends ConsumerStatefulWidget {
  const _GroupManagementSheet({
    required this.conversation,
    required this.currentUserId,
  });

  final ChatConversation conversation;
  final String currentUserId;

  @override
  ConsumerState<_GroupManagementSheet> createState() =>
      _GroupManagementSheetState();
}

class _GroupManagementSheetState extends ConsumerState<_GroupManagementSheet> {
  late final TextEditingController _titleController;
  final _searchController = TextEditingController();
  late List<ChatParticipant> _members;
  String _query = '';
  bool _busy = false;

  bool get _isAdmin =>
      widget.conversation.createdBy == widget.currentUserId ||
      widget.conversation.currentUserRole == 'admin';

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.conversation.title);
    _members = List<ChatParticipant>.of(widget.conversation.members);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final results = !_isAdmin || _query.length < 2
        ? null
        : ref.watch(creatorSearchProvider(_query));

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        4,
        18,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.82,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Group settings',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              '${_members.length} members',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
            if (_isAdmin) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _titleController,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'Group name',
                        counterText: '',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Save group name',
                    onPressed: _busy ? null : _saveName,
                    icon: const Icon(Icons.check_rounded),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'Members',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView(
                children: [
                  for (final member in _members)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: colors.primaryContainer,
                        foregroundColor: colors.onPrimaryContainer,
                        backgroundImage:
                            member.avatarUrl == null ||
                                member.avatarUrl!.isEmpty
                            ? null
                            : NetworkImage(member.avatarUrl!),
                        child:
                            member.avatarUrl == null ||
                                member.avatarUrl!.isEmpty
                            ? Text(
                                member.displayName.isEmpty
                                    ? 'D'
                                    : member.displayName[0].toUpperCase(),
                              )
                            : null,
                      ),
                      title: Text(member.displayName),
                      subtitle: Text(
                        '@${member.username}${member.role == 'admin' ? ' · admin' : ''}',
                      ),
                      trailing:
                          _isAdmin && member.userId != widget.currentUserId
                          ? IconButton(
                              tooltip: 'Remove member',
                              onPressed: _busy
                                  ? null
                                  : () => _removeMember(member),
                              icon: const Icon(Icons.person_remove_outlined),
                            )
                          : member.userId == widget.currentUserId
                          ? const Text('You')
                          : null,
                    ),
                  if (_isAdmin) ...[
                    const Divider(height: 26),
                    Text(
                      'Add developers',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _searchController,
                      onChanged: (value) =>
                          setState(() => _query = value.trim()),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search_rounded),
                        hintText: 'Search by username',
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                    ),
                    if (results != null)
                      results.when(
                        loading: () => const Padding(
                          padding: EdgeInsets.all(18),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                        error: (error, stackTrace) => Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            'Could not search developers.',
                            style: TextStyle(color: colors.error),
                          ),
                        ),
                        data: (creators) {
                          final available = creators
                              .where(
                                (creator) => !_members.any(
                                  (member) => member.userId == creator.id,
                                ),
                              )
                              .toList(growable: false);
                          if (available.isEmpty) {
                            return const Padding(
                              padding: EdgeInsets.all(12),
                              child: Text('No new developers found.'),
                            );
                          }
                          return Column(
                            children: [
                              for (final creator in available.take(8))
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: CircleAvatar(
                                    backgroundColor: colors.primaryContainer,
                                    backgroundImage:
                                        creator.avatarUrl == null ||
                                            creator.avatarUrl!.isEmpty
                                        ? null
                                        : NetworkImage(creator.avatarUrl!),
                                    child:
                                        creator.avatarUrl == null ||
                                            creator.avatarUrl!.isEmpty
                                        ? Text(
                                            creator.displayName.isEmpty
                                                ? 'D'
                                                : creator.displayName[0]
                                                      .toUpperCase(),
                                          )
                                        : null,
                                  ),
                                  title: Text(creator.displayName),
                                  subtitle: Text('@${creator.username}'),
                                  trailing: IconButton(
                                    tooltip: 'Add to group',
                                    onPressed: _busy
                                        ? null
                                        : () => _addMember(creator),
                                    icon: const Icon(Icons.person_add_alt_1),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _leaveGroup,
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Leave group'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveName() async {
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    setState(() => _busy = true);
    try {
      await repository.renameGroup(
        conversationId: widget.conversation.id,
        title: _titleController.text,
      );
      ref.invalidate(conversationsProvider);
      _showMessage('Group name updated.');
    } catch (_) {
      _showMessage('Could not update the group name.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addMember(SocialCreator creator) async {
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    setState(() => _busy = true);
    try {
      await repository.addConversationMembers(
        conversationId: widget.conversation.id,
        userIds: [creator.id],
      );
      setState(() {
        _members.add(
          ChatParticipant(
            userId: creator.id,
            username: creator.username,
            displayName: creator.displayName,
            avatarUrl: creator.avatarUrl,
            role: 'member',
          ),
        );
        _searchController.clear();
        _query = '';
      });
      ref.invalidate(conversationsProvider);
      _showMessage('Developer added to the group.');
    } catch (_) {
      _showMessage('Could not add this developer.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeMember(ChatParticipant member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove member?'),
        content: Text('Remove ${member.displayName} from this group?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    setState(() => _busy = true);
    try {
      await repository.removeConversationMember(
        conversationId: widget.conversation.id,
        userId: member.userId,
      );
      setState(
        () => _members.removeWhere((item) => item.userId == member.userId),
      );
      ref.invalidate(conversationsProvider);
      _showMessage('Member removed.');
    } catch (_) {
      _showMessage('Could not remove this member.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leaveGroup() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Leave this group?'),
        content: const Text(
          'You will stop receiving messages from this conversation. '
          'If you are the only admin, admin rights will pass to the oldest remaining member.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Leave group'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    setState(() => _busy = true);
    try {
      await repository.leaveConversation(widget.conversation.id);
      ref.invalidate(conversationsProvider);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      _showMessage('Could not leave this group.');
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ChatEmptyState extends StatelessWidget {
  const _ChatEmptyState();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.forum_outlined,
              size: 38,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              'No messages yet.',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatErrorState extends StatelessWidget {
  const _ChatErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 38),
            const SizedBox(height: 10),
            const Text('Messages could not be loaded.'),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

String _messageTime(DateTime date) {
  final local = date.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
}
