import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../application/collaboration_providers.dart';
import '../data/collaboration_repository.dart';
import '../domain/developer_session.dart';

const _meetingBaseUrl = String.fromEnvironment(
  'HELLODEV_MEETING_BASE_URL',
  defaultValue: 'https://meet.jit.si',
);

class CodingRoomScreen extends ConsumerStatefulWidget {
  const CodingRoomScreen({required this.sessionId, super.key});

  final String sessionId;

  @override
  ConsumerState<CodingRoomScreen> createState() => _CodingRoomScreenState();
}

class _CodingRoomScreenState extends ConsumerState<CodingRoomScreen> {
  final _codeController = TextEditingController();
  final _messageController = TextEditingController();
  final _codeFocus = FocusNode();
  Timer? _saveTimer;
  Stream<List<Map<String, dynamic>>>? _sessionStream;
  Stream<List<Map<String, dynamic>>>? _messagesStream;
  CollaborationRepository? _roomRepository;
  bool _joinAttempted = false;
  bool _joining = false;
  bool _joined = false;
  bool _sending = false;
  bool _savingCode = false;
  bool _hasLocalEdits = false;
  int _codeVersion = 0;
  String _syncLabel = 'Synced';

  @override
  void initState() {
    super.initState();
    _roomRepository = ref.read(collaborationRepositoryProvider);
    _joinRoom();
  }

  @override
  void dispose() {
    if (_joinAttempted) {
      final repository = _roomRepository;
      if (repository != null) {
        unawaited(repository.leaveSession(widget.sessionId).catchError((_) {}));
      }
    }
    _saveTimer?.cancel();
    _codeController.dispose();
    _messageController.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _joinRoom() async {
    final repository = _roomRepository;
    if (repository == null) return;
    setState(() => _joining = true);
    try {
      _joinAttempted = true;
      await repository.joinSession(widget.sessionId);
      await ref.read(developerSessionProvider(widget.sessionId).future);
      if (!mounted) return;
      setState(() {
        _joined = true;
        _joining = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _joining = false;
        _joined = false;
      });
    }
  }

  void _scheduleCodeSave() {
    _hasLocalEdits = true;
    setState(() => _syncLabel = 'Syncing…');
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 850), _saveCode);
  }

  Future<void> _saveCode() async {
    if (_savingCode || !_hasLocalEdits || !mounted) return;
    final repository = ref.read(collaborationRepositoryProvider);
    if (repository == null) return;

    _saveTimer?.cancel();
    final submittedCode = _codeController.text;
    final expectedVersion = _codeVersion;
    var savedSuccessfully = false;
    setState(() => _savingCode = true);
    try {
      final version = await repository.updateSharedCode(
        sessionId: widget.sessionId,
        code: submittedCode,
        expectedVersion: expectedVersion,
      );
      savedSuccessfully = true;
      if (!mounted) return;
      setState(() {
        _codeVersion = version;
        _hasLocalEdits = _codeController.text != submittedCode;
        _syncLabel = _hasLocalEdits ? 'Syncing…' : 'Synced';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _syncLabel = 'Not synced — review or retry');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is PostgrestException
                ? error.message
                : 'The shared code could not be saved. Check the connection or reload the latest version.',
          ),
          action: SnackBarAction(
            label: 'Reload',
            onPressed: _reloadLatestCode,
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _savingCode = false);
        // Only auto-save again after a successful commit when the user typed
        // more text while that commit was in flight. Network errors wait for
        // an explicit retry instead of creating a rapid retry loop.
        if (savedSuccessfully && _hasLocalEdits) {
          _saveTimer = Timer(const Duration(milliseconds: 850), _saveCode);
        }
      }
    }
  }

  Future<void> _reloadLatestCode() async {
    final repository = ref.read(collaborationRepositoryProvider);
    if (repository == null) return;
    try {
      final latest = await repository.fetchSession(widget.sessionId);
      if (!mounted) return;
      _saveTimer?.cancel();
      _codeController.value = TextEditingValue(
        text: latest.codeContent,
        selection: TextSelection.collapsed(offset: latest.codeContent.length),
      );
      setState(() {
        _codeVersion = latest.codeVersion;
        _hasLocalEdits = false;
        _syncLabel = 'Synced';
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not reload the latest shared code.')),
      );
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _sending) return;
    final repository = ref.read(collaborationRepositoryProvider);
    if (repository == null) return;
    setState(() => _sending = true);
    try {
      await repository.sendMessage(sessionId: widget.sessionId, body: text);
      _messageController.clear();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not send the message.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }


  String _videoRoomUrl(DeveloperSession session) {
    final baseUrl = _meetingBaseUrl.endsWith('/')
        ? _meetingBaseUrl.substring(0, _meetingBaseUrl.length - 1)
        : _meetingBaseUrl;
    return '$baseUrl/hellodev-${session.id.replaceAll('-', '')}';
  }

  Future<void> _openVideoRoom(DeveloperSession session) async {
    final launched = await launchUrl(
      Uri.parse(_videoRoomUrl(session)),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the video room.')),
      );
    }
  }

  Future<void> _showVideoRoomQr(DeveloperSession session) async {
    final url = _videoRoomUrl(session);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Invite developers to the live call'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrImageView(
              data: url,
              version: QrVersions.auto,
              size: 196,
              gapless: false,
              backgroundColor: Colors.white,
            ),
            const SizedBox(height: 12),
            const Text(
              'Scan this code to open the video room. The shared code and discussion stay in HelloDev.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            SelectableText(
              url,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: url));
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Video room link copied.')),
                );
              }
            },
            child: const Text('Copy link'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _editLiveShareLink(DeveloperSession session) async {
    final controller = TextEditingController(
      text: session.vscodeLiveShareUrl ?? '',
    );
    final value = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Connect VS Code Live Share'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'Live Share invitation URL',
            hintText: 'https://prod.liveshare.vsengsaas.visualstudio.com/...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, ''),
            child: const Text('Remove'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save link'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !mounted) return;

    try {
      await ref.read(collaborationRepositoryProvider)?.updateVsCodeLiveShareUrl(
        sessionId: session.id,
        url: value,
      );
      ref.invalidate(developerSessionProvider(widget.sessionId));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              value.isEmpty
                  ? 'VS Code link removed.'
                  : 'VS Code Live Share connected.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error.toString().replaceFirst('ArgumentError: ', ''),
            ),
          ),
        );
      }
    }
  }

  Future<void> _openLiveShare(DeveloperSession session) async {
    final url = session.vscodeLiveShareUrl;
    if (url == null || url.isEmpty) return;
    final launched = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open the VS Code Live Share link.'),
        ),
      );
    }
  }

  Future<void> _endSession() async {
    final repository = ref.read(collaborationRepositoryProvider);
    if (repository == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('End this session?'),
        content: const Text('Participants will no longer be able to edit or send messages in this room.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep live'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('End session'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await repository.endSession(widget.sessionId);
      ref.invalidate(developerSessionProvider(widget.sessionId));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not end the session.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionAsync = ref.watch(developerSessionProvider(widget.sessionId));
    final participantsAsync = ref.watch(
      developerSessionParticipantsProvider(widget.sessionId),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Coding room'),
        actions: [
          sessionAsync.maybeWhen(
            data: (session) => session.hostId == ref.read(collaborationRepositoryProvider)?.currentUserId && session.isLive
                ? IconButton(
                    tooltip: 'End session',
                    onPressed: _endSession,
                    icon: const Icon(Icons.stop_circle_outlined),
                  )
                : const SizedBox.shrink(),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: sessionAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _RoomMessage(
          title: 'This coding room is unavailable',
          message: 'It may have ended or you may not have access.',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(developerSessionProvider(widget.sessionId)),
        ),
        data: (session) {
          if (!_joined && !_joining) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  const Text('Joining coding room…'),
                  TextButton(onPressed: _joinRoom, child: const Text('Retry')),
                ],
              ),
            );
          }
          if (_joining || !_joined) {
            return const Center(child: CircularProgressIndicator());
          }
          final participants = participantsAsync.maybeWhen(
            data: (items) => items,
            orElse: () => session.participants,
          );
          return _buildRoom(session, participants: participants);
        },
      ),
    );
  }

  Widget _buildRoom(
    DeveloperSession initialSession, {
    required List<DeveloperSessionParticipant> participants,
  }) {
    final repository = ref.watch(collaborationRepositoryProvider);
    if (repository == null) return const SizedBox.shrink();
    final sessionStream = _sessionStream ??= repository.watchSession(widget.sessionId);
    final messagesStream = _messagesStream ??= repository.watchMessages(widget.sessionId);
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: sessionStream,
      builder: (context, snapshot) {
        final row = snapshot.data?.isNotEmpty == true ? snapshot.data!.first : null;
        final session = row == null
            ? initialSession
            : initialSession.copyWith(
                codeContent: row['code_content'] as String? ?? initialSession.codeContent,
                codeVersion: (row['code_version'] as num?)?.toInt() ?? initialSession.codeVersion,
                status: row['status'] as String? ?? initialSession.status,
                participantCount: participants.length,
                participants: participants,
                vscodeLiveShareUrl:
                    row['vscode_live_share_url'] as String?,
                clearVsCodeLiveShareUrl:
                    row.containsKey('vscode_live_share_url') &&
                    row['vscode_live_share_url'] == null,
              );
        if (!_codeFocus.hasFocus && !_hasLocalEdits && _codeController.text != session.codeContent) {
          _codeController.text = session.codeContent;
          _codeController.selection = TextSelection.collapsed(offset: _codeController.text.length);
        }
        if (!_hasLocalEdits) _codeVersion = session.codeVersion;
        final canEdit = session.isLive;

        return LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth > 760;
            final codePane = _CodePane(
              session: session,
              controller: _codeController,
              focusNode: _codeFocus,
              canEdit: canEdit,
              syncLabel: _syncLabel,
              onChanged: (_) => _scheduleCodeSave(),
              onSyncNow: _saveCode,
            );
            final discussionPane = _DiscussionPane(
              repository: repository,
              messages: messagesStream,
              sessionId: widget.sessionId,
              currentUserId: repository.currentUserId,
              participants: participants,
              controller: _messageController,
              sending: _sending,
              onSend: _sendMessage,
              ended: !session.isLive,
            );

            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
              child: Column(
                children: [
                  _SessionPresenceHeader(
                    session: session,
                    participants: participants,
                  ),
                  const SizedBox(height: 9),
                  _LiveRoomMediaBar(
                    session: session,
                    canManageLiveShare:
                        session.hostId == repository.currentUserId,
                    onOpenVideo: () => _openVideoRoom(session),
                    onShowQr: () => _showVideoRoomQr(session),
                    onEditLiveShare: () => _editLiveShareLink(session),
                    onOpenLiveShare: () => _openLiveShare(session),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 6, child: codePane),
                              const SizedBox(width: 12),
                              Expanded(flex: 4, child: discussionPane),
                            ],
                          )
                        : Column(
                            children: [
                              SizedBox(
                                height: constraints.maxHeight * 0.43,
                                child: codePane,
                              ),
                              const SizedBox(height: 10),
                              Expanded(child: discussionPane),
                            ],
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}


class _SessionPresenceHeader extends StatelessWidget {
  const _SessionPresenceHeader({
    required this.session,
    required this.participants,
  });

  final DeveloperSession session;
  final List<DeveloperSessionParticipant> participants;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Row(
      children: [
        _DeveloperAvatar(
          name: session.hostDisplayName,
          imageUrl: session.hostAvatarUrl,
          radius: 22,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                session.hostDisplayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                '@${session.hostUsername} · ${session.topic}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        for (final participant in participants.take(4))
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: _DeveloperAvatar(
              name: participant.displayName,
              imageUrl: participant.avatarUrl,
              radius: 14,
            ),
          ),
      ],
    );
  }
}

class _DeveloperAvatar extends StatelessWidget {
  const _DeveloperAvatar({
    required this.name,
    required this.imageUrl,
    required this.radius,
  });

  final String name;
  final String? imageUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final initial = name.trim().isEmpty ? 'D' : name.trim()[0].toUpperCase();
    return CircleAvatar(
      radius: radius,
      backgroundColor: colors.surfaceContainerHighest,
      backgroundImage: imageUrl == null || imageUrl!.isEmpty
          ? null
          : NetworkImage(imageUrl!),
      child: imageUrl == null || imageUrl!.isEmpty
          ? Text(
              initial,
              style: TextStyle(
                fontSize: radius * .78,
                fontWeight: FontWeight.w900,
              ),
            )
          : null,
    );
  }
}

class _LiveRoomMediaBar extends StatelessWidget {
  const _LiveRoomMediaBar({
    required this.session,
    required this.canManageLiveShare,
    required this.onOpenVideo,
    required this.onShowQr,
    required this.onEditLiveShare,
    required this.onOpenLiveShare,
  });

  final DeveloperSession session;
  final bool canManageLiveShare;
  final VoidCallback onOpenVideo;
  final VoidCallback onShowQr;
  final VoidCallback onEditLiveShare;
  final VoidCallback onOpenLiveShare;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final hasLiveShare = session.vscodeLiveShareUrl?.isNotEmpty == true;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 9, 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.videocam_outlined,
                color: colors.primary,
                size: 22,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Video call & screen share',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      'Join the call to show your camera or share your desktop.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton(
                onPressed: onOpenVideo,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: const Text('Join call'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 3,
            children: [
              TextButton.icon(
                onPressed: onShowQr,
                icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                label: const Text('Invite'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
              TextButton.icon(
                onPressed: hasLiveShare
                    ? onOpenLiveShare
                    : canManageLiveShare
                        ? onEditLiveShare
                        : null,
                icon: Icon(
                  hasLiveShare
                      ? Icons.terminal_rounded
                      : canManageLiveShare
                          ? Icons.add_link_rounded
                          : Icons.hourglass_empty_rounded,
                  size: 16,
                ),
                label: Text(
                  hasLiveShare
                      ? 'Open VS Code'
                      : canManageLiveShare
                          ? 'Connect VS Code'
                          : 'Waiting for host',
                ),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
              if (hasLiveShare && canManageLiveShare)
                IconButton(
                  tooltip: 'Edit VS Code link',
                  visualDensity: VisualDensity.compact,
                  onPressed: onEditLiveShare,
                  icon: const Icon(Icons.edit_outlined, size: 17),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CodePane extends StatelessWidget {
  const _CodePane({
    required this.session,
    required this.controller,
    required this.focusNode,
    required this.canEdit,
    required this.syncLabel,
    required this.onChanged,
    required this.onSyncNow,
  });

  final DeveloperSession session;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool canEdit;
  final String syncLabel;
  final ValueChanged<String> onChanged;
  final VoidCallback onSyncNow;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 10, 10, 10),
            child: Row(
              children: [
                const Icon(Icons.code_rounded, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(session.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)),
                      Text(
                        '${session.programmingLanguage} · v${session.codeVersion} · $syncLabel',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                if (canEdit)
                  TextButton(
                    onPressed: onSyncNow,
                    child: const Text('Sync now'),
                  )
                else
                  const Chip(label: Text('Ended')),
              ],
            ),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              enabled: canEdit,
              expands: true,
              minLines: null,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              textAlignVertical: TextAlignVertical.top,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                height: 1.55,
              ),
              decoration: const InputDecoration(
                hintText: '// Write and share code with the room…',
                border: InputBorder.none,
                contentPadding: EdgeInsets.all(14),
              ),
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _DiscussionPane extends StatelessWidget {
  const _DiscussionPane({
    required this.repository,
    required this.messages,
    required this.sessionId,
    required this.currentUserId,
    required this.participants,
    required this.controller,
    required this.sending,
    required this.onSend,
    required this.ended,
  });

  final CollaborationRepository repository;
  final Stream<List<Map<String, dynamic>>> messages;
  final String sessionId;
  final String? currentUserId;
  final List<DeveloperSessionParticipant> participants;
  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;
  final bool ended;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(Icons.forum_outlined, size: 18),
                const SizedBox(width: 8),
                Text('Room discussion', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)),
              ],
            ),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: messages,
              builder: (context, snapshot) {
                final rows = snapshot.data ?? const <Map<String, dynamic>>[];
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'Discussion is unavailable.',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  );
                }
                if (rows.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'No messages yet. Share an idea, question or code review note.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  reverse: false,
                  padding: const EdgeInsets.all(10),
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    final senderId = row['sender_id'] as String? ?? '';
                    final mine = senderId == currentUserId;
                    final sender = participants.firstWhere(
                      (person) => person.userId == senderId,
                      orElse: () => DeveloperSessionParticipant(
                        userId: senderId,
                        displayName: 'Developer',
                        username: 'developer',
                        avatarUrl: null,
                        role: 'participant',
                      ),
                    );
                    final body = row['body'] as String? ?? '';
                    final created = DateTime.tryParse(
                      row['created_at']?.toString() ?? '',
                    );
                    return Align(
                      alignment: mine
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 340),
                        margin: const EdgeInsets.only(bottom: 9),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (!mine) ...[
                              _DeveloperAvatar(
                                name: sender.displayName,
                                imageUrl: sender.avatarUrl,
                                radius: 13,
                              ),
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: mine
                                      ? colors.primaryContainer
                                      : colors.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      mine ? 'You' : sender.displayName,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w900,
                                          ),
                                    ),
                                    const SizedBox(height: 3),
                                    SelectableText(
                                      body,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(height: 1.4),
                                    ),
                                    if (created != null)
                                      Align(
                                        alignment: Alignment.bottomRight,
                                        child: Text(
                                          '${created.toLocal().hour.toString().padLeft(2, '0')}:${created.toLocal().minute.toString().padLeft(2, '0')}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                                fontSize: 9,
                                              ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 8, 5, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    enabled: !ended && !sending,
                    minLines: 1,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'Message the room',
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                    ),
                    onSubmitted: (_) => onSend(),
                  ),
                ),
                IconButton(
                  tooltip: 'Send message',
                  onPressed: ended || sending ? null : onSend,
                  icon: sending
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoomMessage extends StatelessWidget {
  const _RoomMessage({
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.code_off_rounded, size: 36, color: colors.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 5),
            Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
            if (onAction != null) ...[
              const SizedBox(height: 12),
              TextButton(onPressed: onAction, child: Text(actionLabel ?? 'Retry')),
            ],
          ],
        ),
      ),
    );
  }
}
