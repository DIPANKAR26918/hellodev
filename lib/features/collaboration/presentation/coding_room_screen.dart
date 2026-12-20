import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../application/collaboration_providers.dart';
import '../data/collaboration_repository.dart';
import '../domain/developer_session.dart';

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
    _joinRoom();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _codeController.dispose();
    _messageController.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _joinRoom() async {
    final repository = ref.read(collaborationRepositoryProvider);
    if (repository == null) return;
    setState(() => _joining = true);
    try {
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
          return _buildRoom(session);
        },
      ),
    );
  }

  Widget _buildRoom(DeveloperSession initialSession) {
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
                participantCount: initialSession.participantCount,
              );
        if (!_codeFocus.hasFocus && !_hasLocalEdits && _codeController.text != session.codeContent) {
          _codeController.text = session.codeContent;
          _codeController.selection = TextSelection.collapsed(offset: _codeController.text.length);
        }
        if (!_hasLocalEdits) _codeVersion = session.codeVersion;
        final isHost = session.hostId == repository.currentUserId;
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
              onChanged: _scheduleCodeSave,
              onSyncNow: _saveCode,
            );
            final discussionPane = _DiscussionPane(
              repository: repository,
              messages: messagesStream,
              sessionId: widget.sessionId,
              currentUserId: repository.currentUserId,
              controller: _messageController,
              sending: _sending,
              onSend: _sendMessage,
              ended: !session.isLive,
            );

            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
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
                        SizedBox(height: constraints.maxHeight * 0.59, child: codePane),
                        const SizedBox(height: 10),
                        Expanded(child: discussionPane),
                      ],
                    ),
            );
          },
        );
      },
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
    required this.controller,
    required this.sending,
    required this.onSend,
    required this.ended,
  });

  final CollaborationRepository repository;
  final Stream<List<Map<String, dynamic>>> messages;
  final String sessionId;
  final String? currentUserId;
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
                    final body = row['body'] as String? ?? '';
                    final created = DateTime.tryParse(row['created_at']?.toString() ?? '');
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 320),
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                        decoration: BoxDecoration(
                          color: mine ? colors.primaryContainer : colors.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(mine ? 'You' : 'Developer',
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w900)),
                            const SizedBox(height: 3),
                            SelectableText(body, style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.4)),
                            if (created != null)
                              Align(
                                alignment: Alignment.bottomRight,
                                child: Text(
                                  '${created.toLocal().hour.toString().padLeft(2, '0')}:${created.toLocal().minute.toString().padLeft(2, '0')}',
                                  style: Theme.of(context).textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant, fontSize: 9),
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
