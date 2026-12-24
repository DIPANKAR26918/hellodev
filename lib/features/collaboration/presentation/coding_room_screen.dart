import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../application/collaboration_providers.dart';
import '../data/collaboration_repository.dart';
import '../domain/developer_session.dart';

class CodingRoomScreen extends ConsumerStatefulWidget {
  const CodingRoomScreen({required this.sessionId, super.key});

  final String sessionId;

  @override
  ConsumerState<CodingRoomScreen> createState() => _CodingRoomScreenState();
}

class _CodingRoomScreenState extends ConsumerState<CodingRoomScreen>
    with WidgetsBindingObserver {
  final _messageController = TextEditingController();
  final _codeController = TextEditingController();
  final _codeFocus = FocusNode();

  CollaborationRepository? _repository;
  Room? _room;
  EventsListener<RoomEvent>? _roomEvents;
  StreamSubscription<List<Map<String, dynamic>>>? _sessionSubscription;
  StreamSubscription<List<DeveloperSessionParticipant>>? _participantsSubscription;
  Stream<List<Map<String, dynamic>>>? _messagesStream;
  Timer? _saveTimer;
  Timer? _clockTimer;
  Timer? _presenceTimer;

  bool _joining = false;
  bool _joined = false;
  bool _sending = false;
  bool _savingCode = false;
  bool _hasLocalEdits = false;
  bool _cameraEnabled = false;
  bool _microphoneEnabled = false;
  bool _screenSharing = false;
  bool _screenPaused = false;
  bool _ending = false;
  bool _sessionEnded = false;

  int _codeVersion = 0;
  String _syncLabel = 'Synced';
  String? _connectionError;
  DateTime? _sessionStartedAt;
  DateTime? _screenShareStartedAt;
  Duration _screenShareAccumulated = Duration.zero;
  Duration _sessionElapsed = Duration.zero;
  int _viewerCount = 0;

  bool get _isDesktopWeb {
    if (!kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux;
  }

  bool get _isHost =>
      _repository?.currentUserId != null &&
      _repository?.currentUserId == _activeSession?.hostId;

  bool get _canEditCode {
    final session = _activeSession;
    return session != null &&
        session.isLive &&
        (_isHost || session.isPairProgramming);
  }

  DeveloperSession? _activeSession;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      unawaited(WakelockPlus.enable());
    }
    _repository = ref.read(collaborationRepositoryProvider);
    unawaited(_joinRoom());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_sessionEnded) {
      unawaited(WakelockPlus.enable());
    } else {
      unawaited(WakelockPlus.disable());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(WakelockPlus.disable());
    _saveTimer?.cancel();
    _clockTimer?.cancel();
    _presenceTimer?.cancel();
    unawaited(_sessionSubscription?.cancel() ?? Future<void>.value());
    unawaited(_participantsSubscription?.cancel() ?? Future<void>.value());
    _roomEvents?.dispose();
    final room = _room;
    if (room != null) {
      room.removeListener(_onRoomChanged);
      unawaited(() async {
        await room.disconnect();
        await room.dispose();
      }());
    }
    final repository = _repository;
    if (repository != null) {
      unawaited(repository.leaveSession(widget.sessionId).catchError((_) {}));
    }
    _messageController.dispose();
    _codeController.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _joinRoom() async {
    if (_joining || _joined) return;
    final repository = _repository;
    if (repository == null) {
      setState(() => _connectionError = 'Sign in to join this Live Studio room.');
      return;
    }

    setState(() {
      _joining = true;
      _connectionError = null;
    });

    Room? pendingRoom;
    EventsListener<RoomEvent>? pendingEvents;
    var participantPresenceCreated = false;
    try {
      final session = await ref.read(
        developerSessionProvider(widget.sessionId).future,
      );
      // Keep the host identity even when an old cached tile opens an ended
      // session. This lets the screen render its ended state immediately.
      _activeSession = session;
      if (!session.isLive) {
        _sessionEnded = true;
        ref.invalidate(developerLiveSessionsProvider);
        throw StateError('This Live Studio session has already ended.');
      }
      await repository.joinSession(widget.sessionId);
      participantPresenceCreated = true;
      final credentials = await repository.createLiveRoomCredentials(
        sessionId: widget.sessionId,
      );

      final room = Room(
        roomOptions: const RoomOptions(
          adaptiveStream: true,
          dynacast: true,
        ),
      );
      pendingRoom = room;
      final events = room.createListener()
        ..on<RoomDisconnectedEvent>((event) {
          if (!mounted || _sessionEnded) return;
          setState(() {
            _joined = false;
            _connectionError = 'The live connection was interrupted. Rejoin the room.';
          });
        })
        ..on<ParticipantConnectedEvent>((event) {
          if (mounted) setState(() {});
        })
        ..on<ParticipantDisconnectedEvent>((event) {
          if (mounted) setState(() {});
        });

      pendingEvents = events;
      await room.connect(credentials.serverUrl, credentials.token);

      _room = room;
      _roomEvents = events;
      pendingRoom = null;
      pendingEvents = null;
      room.addListener(_onRoomChanged);
      _sessionSubscription = repository.watchSession(widget.sessionId).listen(
        _onSessionRows,
        onError: (Object error, StackTrace stackTrace) {
          // Keep the call alive during a transient realtime outage.
        },
      );
      _viewerCount = session.liveViewerCount;
      _participantsSubscription = repository
          .watchSessionParticipants(widget.sessionId)
          .listen(
        (participants) {
          if (!mounted) return;
          setState(() {
            _viewerCount = participants
                .where((participant) => participant.role != 'host')
                .length;
            _activeSession = _activeSession?.copyWith(
              participantCount: participants.length,
              participants: participants,
            );
          });
        },
        onError: (Object error, StackTrace stackTrace) {
          // Keep the last known audience and participant profiles on reconnect.
        },
      );
      _activeSession = session;
      _sessionStartedAt = session.createdAt;
      _sessionElapsed = DateTime.now().difference(session.createdAt);
      _codeVersion = session.codeVersion;
      _codeController.text = session.codeContent;

      // A phone starts the host camera automatically. On desktop web, the
      // screen-share companion starts quietly and lets the host choose the
      // entire monitor before publishing anything.
      if (credentials.isHost && !_isDesktopWeb) {
        try {
          await room.localParticipant!.setCameraEnabled(true);
          _cameraEnabled = true;
        } catch (error) {
          _connectionError = 'Camera is unavailable. You can still continue.';
        }
        try {
          await room.localParticipant!.setMicrophoneEnabled(true);
          _microphoneEnabled = true;
        } catch (_) {
          // A camera-only stream remains valid when microphone permission is denied.
        }
      }

      if (!mounted) {
        await room.disconnect();
        return;
      }
      setState(() {
        _joined = true;
        _joining = false;
      });
      unawaited(_touchPresence());
      _presenceTimer?.cancel();
      _presenceTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        unawaited(_touchPresence());
      });
      _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        final now = DateTime.now();
        setState(() {
          final started = _sessionStartedAt;
          if (started != null) _sessionElapsed = now.difference(started);
        });
      });
    } catch (error) {
      await pendingEvents?.dispose();
      final failedRoom = pendingRoom;
      if (failedRoom != null) {
        await failedRoom.disconnect();
        await failedRoom.dispose();
      }
      if (participantPresenceCreated) {
        try {
          await repository.leaveSession(widget.sessionId);
        } catch (_) {
          // A failed token/connection attempt must not leave stale audience presence.
        }
      }
      if (!mounted) return;
      setState(() {
        _joining = false;
        _joined = false;
        _connectionError = _friendlyConnectionError(error);
      });
    }
  }

  String _friendlyConnectionError(Object error) {
    final message = error.toString().replaceFirst('Bad state: ', '');
    if (message.contains('LiveKit server credentials')) {
      return message;
    }
    if (message.contains('not been configured')) {
      return message;
    }
    if (message.contains('already ended')) {
      return message;
    }
    if (message.contains('401') || message.contains('expired')) {
      return 'Your sign-in has expired. Sign in again, then rejoin the room.';
    }
    return message.isEmpty
        ? 'Could not join this live room. Check your connection and try again.'
        : message;
  }

  Future<void> _touchPresence() async {
    final repository = _repository;
    if (repository == null || !_joined || _sessionEnded) return;
    try {
      await repository.touchSessionPresence(widget.sessionId);
    } catch (_) {
      // A transient heartbeat failure should not interrupt the live room.
    }
  }

  void _onSessionRows(List<Map<String, dynamic>> rows) {
    if (!mounted || rows.isEmpty) return;
    final row = rows.first;
    if (row['status'] == 'ended') {
      if (_sessionEnded) return;
      _sessionEnded = true;
      _saveTimer?.cancel();
      _clockTimer?.cancel();
      _presenceTimer?.cancel();
      ref.invalidate(developerLiveSessionsProvider);
      setState(() {
        _joined = false;
        _joining = false;
        _hasLocalEdits = false;
        _connectionError = 'The host has ended this live session.';
      });
      final room = _room;
      if (room != null) {
        room.removeListener(_onRoomChanged);
        unawaited(room.disconnect());
      }
      return;
    }

    final remoteCode = row['code_content'] as String? ?? '';
    final remoteVersion = (row['code_version'] as num?)?.toInt() ?? _codeVersion;
    final activeSession = _activeSession;
    final remoteBroadcastStatus =
        row['broadcast_status'] as String? ?? activeSession?.broadcastStatus;
    final remotePlaybackUrl = row['playback_url'] as String?;
    if (activeSession != null &&
        (remoteBroadcastStatus != activeSession.broadcastStatus ||
            remotePlaybackUrl != activeSession.playbackUrl)) {
      setState(() {
        _activeSession = activeSession.copyWith(
          broadcastStatus: remoteBroadcastStatus,
          playbackUrl: remotePlaybackUrl,
          clearPlaybackUrl: remotePlaybackUrl == null,
        );
      });
    }
    if (!_hasLocalEdits && !_codeFocus.hasFocus) {
      if (remoteCode != _codeController.text) {
        _codeController.value = TextEditingValue(
          text: remoteCode,
          selection: TextSelection.collapsed(offset: remoteCode.length),
        );
      }
      if (remoteVersion != _codeVersion) {
        setState(() {
          _codeVersion = remoteVersion;
          _syncLabel = 'Synced';
        });
      }
    }
  }

  void _onRoomChanged() {
    if (!mounted) return;
    final participant = _room?.localParticipant;
    if (participant == null) return;
    final publications = participant.trackPublications.values;

    final sharing = publications.any(
      (publication) =>
          publication.source == TrackSource.screenShareVideo &&
          publication.track != null,
    );

    setState(() {
      if (_screenSharing && !sharing) {
        // The browser's own stop-sharing control can end capture at any time.
        _finishScreenShareInterval();
        _screenPaused = false;
      }
      _screenSharing = sharing;
      _cameraEnabled = publications.any(
        (publication) =>
            publication.source == TrackSource.camera &&
            publication.track != null &&
            !publication.muted,
      );
      _microphoneEnabled = publications.any(
        (publication) =>
            publication.source == TrackSource.microphone &&
            publication.track != null &&
            !publication.muted,
      );
    });
  }

  Duration get _currentScreenShareDuration {
    final started = _screenShareStartedAt;
    return _screenShareAccumulated +
        (started == null ? Duration.zero : DateTime.now().difference(started));
  }

  void _finishScreenShareInterval() {
    final started = _screenShareStartedAt;
    if (started != null) {
      _screenShareAccumulated += DateTime.now().difference(started);
      _screenShareStartedAt = null;
    }
  }

  Future<void> _toggleCamera() async {
    final participant = _room?.localParticipant;
    if (participant == null || !_isHost) return;
    try {
      await participant.setCameraEnabled(!_cameraEnabled);
      if (mounted) setState(() => _cameraEnabled = !_cameraEnabled);
    } catch (_) {
      _showMessage('Could not change camera state. Check browser or device permission.');
    }
  }

  Future<void> _toggleMicrophone() async {
    final participant = _room?.localParticipant;
    if (participant == null || !_isHost) return;
    try {
      await participant.setMicrophoneEnabled(!_microphoneEnabled);
      if (mounted) setState(() => _microphoneEnabled = !_microphoneEnabled);
    } catch (_) {
      _showMessage('Could not change microphone state. Check browser or device permission.');
    }
  }

  Future<void> _toggleScreenShare() async {
    final participant = _room?.localParticipant;
    if (participant == null || !_isHost || !_isDesktopWeb) return;

    if (_screenSharing) {
      try {
        await participant.setScreenShareEnabled(false);
        _finishScreenShareInterval();
        if (mounted) {
          setState(() {
            _screenSharing = false;
            _screenPaused = true;
          });
        }
      } catch (_) {
        _showMessage('Could not pause screen sharing. Use the browser sharing indicator to stop it.');
      }
      return;
    }

    try {
      // The browser's native picker asks the user to choose a monitor,
      // application window or tab. HelloDev never reads the screen silently.
      await participant.setScreenShareEnabled(true);
      if (mounted) {
        setState(() {
          _screenSharing = true;
          _screenPaused = false;
          _screenShareStartedAt = DateTime.now();
        });
      }
    } catch (_) {
      _showMessage(
        'Screen sharing was not started. Choose a screen in the browser permission window and allow capture.',
      );
    }
  }

  Future<void> _stopScreenShare() async {
    final participant = _room?.localParticipant;
    if (participant == null || !_screenSharing) return;
    try {
      await participant.setScreenShareEnabled(false);
    } catch (_) {
      // Continue clearing the local state; the browser may already have stopped it.
    }
    _finishScreenShareInterval();
    if (mounted) {
      setState(() {
        _screenSharing = false;
        _screenPaused = false;
      });
    }
  }

  void _scheduleCodeSave() {
    if (!_canEditCode) return;
    _hasLocalEdits = true;
    setState(() => _syncLabel = 'Syncing…');
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 850), _saveCode);
  }

  Future<void> _saveCode() async {
    if (_savingCode || !_hasLocalEdits || !mounted) return;
    final repository = _repository;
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
      setState(() => _syncLabel = 'Not synced — retry or reload');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is PostgrestException
                ? error.message
                : 'Shared code could not be synced.',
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
        if (savedSuccessfully && _hasLocalEdits) {
          _saveTimer = Timer(const Duration(milliseconds: 850), _saveCode);
        }
      }
    }
  }

  Future<void> _reloadLatestCode() async {
    final repository = _repository;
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
      _showMessage('Could not reload the latest shared code.');
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _sending) return;
    final repository = _repository;
    if (repository == null) return;
    setState(() => _sending = true);
    try {
      await repository.sendMessage(sessionId: widget.sessionId, body: text);
      _messageController.clear();
    } catch (_) {
      _showMessage('Could not send the message. Try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _endSession() async {
    final repository = _repository;
    if (repository == null || !_isHost || _ending) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('End this live session?'),
        content: const Text(
          'The stream will stop for everyone and the room will become read-only.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep live'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('End stream'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _ending = true);
    try {
      await _stopScreenShare();
      // Device permissions or an already-disconnected room must not prevent
      // the server-side session from being closed.
      try {
        await _room?.localParticipant?.setCameraEnabled(false);
      } catch (_) {
        // The room may already have stopped publishing.
      }
      try {
        await _room?.localParticipant?.setMicrophoneEnabled(false);
      } catch (_) {
        // The room may already have stopped publishing.
      }
      await repository.endSession(widget.sessionId);

      _sessionEnded = true;
      _saveTimer?.cancel();
      _clockTimer?.cancel();
      _presenceTimer?.cancel();
      ref.invalidate(developerLiveSessionsProvider);
      if (mounted) {
        setState(() {
          _ending = false;
          _joined = false;
          _hasLocalEdits = false;
          _connectionError = null;
        });
        _showMessage('Your live session has ended.');
      }

      // The room is already marked ended in Supabase. Disconnecting the
      // local LiveKit client is cleanup and must not turn a successful end
      // into a misleading failure message.
      try {
        await _room?.disconnect();
      } catch (_) {
        // The remote room may already have closed the connection.
      }
    } catch (error) {
      if (mounted) {
        setState(() => _ending = false);
        final message = error.toString().replaceFirst('Bad state: ', '');
        _showMessage('Could not end the session: $message');
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _formatDuration(Duration duration) {
    final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    String two(int value) => value.toString().padLeft(2, '0');
    return hours > 0
        ? '${two(hours)}:${two(minutes)}:${two(seconds)}'
        : '${two(minutes)}:${two(seconds)}';
  }

  @override
  Widget build(BuildContext context) {
    final sessionAsync = ref.watch(developerSessionProvider(widget.sessionId));
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Live Studio'),
        actions: [
          if (!_sessionEnded && (_activeSession?.isLive ?? true))
            if (_isHost)
              IconButton(
                tooltip: 'End live session',
                onPressed: _ending ? null : _endSession,
                icon: const Icon(Icons.stop_circle_outlined),
              )
            else
              IconButton(
                tooltip: 'Leave room',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.logout_rounded),
              ),
          const SizedBox(width: 6),
        ],
      ),
      body: sessionAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _RoomMessage(
          title: 'This live room is unavailable',
          message: 'It may have ended or you may not have access.',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(developerSessionProvider(widget.sessionId)),
        ),
        data: (session) {
          _activeSession ??= session;
          final activeSession = _activeSession ?? session;
          if (_sessionEnded) {
            return _RoomMessage(
              title: 'This stream has ended',
              message: 'The host has closed this Live Studio room.',
              actionLabel: 'Back to Live Studio',
              onAction: () => Navigator.of(context).maybePop(),
            );
          }
          if (!_joined) {
            return _RoomMessage(
              title: _joining ? 'Joining the live room…' : 'Could not join the stream',
              message: _connectionError ??
                  'Connect to the live room to watch the host and join the discussion.',
              actionLabel: _joining ? null : 'Try again',
              onAction: _joining ? null : _joinRoom,
              loading: _joining,
            );
          }
          if (!activeSession.isLive) {
            return _RoomMessage(
              title: 'This stream has ended',
              message: 'The host has closed this Live Studio room.',
              actionLabel: 'Back to Live Studio',
              onAction: () => Navigator.of(context).maybePop(),
            );
          }
          final room = _room;
          final repository = _repository;
          if (room == null || repository == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!_codeFocus.hasFocus &&
              !_hasLocalEdits &&
              _codeController.text != activeSession.codeContent) {
            _codeController.text = activeSession.codeContent;
            _codeVersion = activeSession.codeVersion;
          }
          return _buildLiveStudio(activeSession, room, repository);
        },
      ),
    );
  }

  Widget _buildLiveStudio(
    DeveloperSession session,
    Room room,
    CollaborationRepository repository,
  ) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final isHost = session.hostId == repository.currentUserId;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 580;
        // On phones the video stage follows viewport width, not total screen
        // height. This protects the live chat/composer from being squeezed
        // below the fold on tall devices.
        final mediaHeight = compact
            ? (constraints.maxWidth * 0.58).clamp(176.0, 232.0).toDouble()
            : (constraints.maxHeight * 0.48).clamp(280.0, 520.0).toDouble();

        return Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 12 : 18,
            compact ? 5 : 10,
            compact ? 12 : 18,
            compact ? 7 : 14,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (compact) ...[
                Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundImage: session.hostAvatarUrl == null
                          ? null
                          : NetworkImage(session.hostAvatarUrl!),
                      child: session.hostAvatarUrl == null
                          ? Text(
                              session.hostDisplayName.trim().isEmpty
                                  ? 'D'
                                  : session.hostDisplayName.characters.first.toUpperCase(),
                            )
                          : null,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            session.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            '${session.hostDisplayName} · @${session.hostUsername}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 7),
                    _LivePill(),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        session.topic,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.visibility_outlined,
                      size: 15,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$_viewerCount watching',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _formatDuration(_sessionElapsed),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ] else
                Row(
                  children: [
                    CircleAvatar(
                      radius: 21,
                      backgroundImage: session.hostAvatarUrl == null
                          ? null
                          : NetworkImage(session.hostAvatarUrl!),
                      child: session.hostAvatarUrl == null
                          ? Text(session.hostDisplayName.characters.first.toUpperCase())
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            session.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            '${session.hostDisplayName} · @${session.hostUsername} · ${session.topic}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _LivePill(),
                    const SizedBox(width: 8),
                    Icon(Icons.visibility_outlined,
                        size: 16, color: colors.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Text(
                      '$_viewerCount watching',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _formatDuration(_sessionElapsed),
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 10),
              SizedBox(
                height: mediaHeight,
                child: _LiveVideoStage(
                  room: room,
                  hostName: session.hostDisplayName,
                  title: session.title,
                  isHost: isHost,
                  isDesktopCompanion: _isDesktopWeb,
                ),
              ),
              const SizedBox(height: 9),
              if (isHost)
                _HostBroadcastControls(
                  isDesktopCompanion: _isDesktopWeb,
                  cameraEnabled: _cameraEnabled,
                  microphoneEnabled: _microphoneEnabled,
                  screenSharing: _screenSharing,
                  screenPaused: _screenPaused,
                  screenShareDuration: _currentScreenShareDuration,
                  formatDuration: _formatDuration,
                  onCamera: _toggleCamera,
                  onMicrophone: _toggleMicrophone,
                  onScreenShare: _toggleScreenShare,
                  onStopScreenShare: _stopScreenShare,
                )
              else
                Row(
                  children: [
                    Icon(Icons.visibility_outlined, size: 17, color: colors.primary),
                    const SizedBox(width: 6),
                    Text(
                      'You are watching live',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 8),
              DefaultTabController(
                length: 2,
                child: Expanded(
                  child: Column(
                    children: [
                      TabBar(
                        tabs: const [
                          Tab(text: 'Live chat'),
                          Tab(text: 'Shared code'),
                        ],
                        labelColor: colors.primary,
                        unselectedLabelColor: colors.onSurfaceVariant,
                        dividerColor: colors.outlineVariant,
                        indicatorSize: TabBarIndicatorSize.label,
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            _RoomChat(
                              stream: _messagesStream ??= repository.watchMessages(widget.sessionId),
                              controller: _messageController,
                              sending: _sending,
                              ended: !session.isLive,
                              currentUserId: repository.currentUserId ?? '',
                              hostId: session.hostId,
                              participants: session.activeParticipants,
                              viewerCount: _viewerCount,
                              onFetchLikedMessages: () =>
                                  repository.fetchMySessionMessageLikes(widget.sessionId),
                              onSend: _sendMessage,
                              onToggleLike: repository.toggleSessionMessageLike,
                              onPin: repository.setSessionMessagePinned,
                              onDelete: repository.deleteSessionMessage,
                            ),
                            _SharedCodeWorkspace(
                              session: session.copyWith(
                                codeContent: _codeController.text,
                                codeVersion: _codeVersion,
                              ),
                              controller: _codeController,
                              focusNode: _codeFocus,
                              canEdit: _canEditCode,
                              syncLabel: _syncLabel,
                              onChanged: (_) => _scheduleCodeSave(),
                              onSyncNow: _saveCode,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LiveVideoTile {
  const _LiveVideoTile({
    required this.track,
    required this.isScreen,
    required this.isLocal,
    required this.identity,
  });

  final VideoTrack track;
  final bool isScreen;
  final bool isLocal;
  final String identity;
}

class _LiveVideoStage extends StatelessWidget {
  const _LiveVideoStage({
    required this.room,
    required this.hostName,
    required this.title,
    required this.isHost,
    required this.isDesktopCompanion,
  });

  final Room room;
  final String hostName;
  final String title;
  final bool isHost;
  final bool isDesktopCompanion;

  List<_LiveVideoTile> _videoTiles() {
    final participants = <Participant>[
      if (room.localParticipant != null) room.localParticipant!,
      ...room.remoteParticipants.values,
    ];
    final tracks = <_LiveVideoTile>[];
    for (final participant in participants) {
      for (final publication in participant.trackPublications.values) {
        final track = publication.track;
        if (track is VideoTrack && !publication.muted) {
          tracks.add(
            _LiveVideoTile(
              track: track,
              isScreen: publication.source == TrackSource.screenShareVideo,
              isLocal: participant is LocalParticipant,
              identity: participant.name,
            ),
          );
        }
      }
    }
    return tracks;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tracks = _videoTiles();
    final screenTracks = tracks.where((track) => track.isScreen).toList();
    final cameraTracks = tracks.where((track) => !track.isScreen).toList();
    final screen = screenTracks.isEmpty ? null : screenTracks.first;
    final camera = cameraTracks.isEmpty ? null : cameraTracks.first;

    return ClipRRect(
      borderRadius: BorderRadius.circular(21),
      child: ColoredBox(
        color: const Color(0xFF101827),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (screen != null)
              VideoTrackRenderer(screen.track)
            else if (camera != null)
              VideoTrackRenderer(camera.track)
            else
              _StageEmptyState(
                hostName: hostName,
                isHost: isHost,
                isDesktopCompanion: isDesktopCompanion,
              ),
            if (screen != null && camera != null)
              Positioned(
                right: 12,
                bottom: 12,
                width: 94,
                height: 132,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white70, width: 1.2),
                    ),
                    child: VideoTrackRenderer(camera.track),
                  ),
                ),
              ),
            Positioned(
              left: 12,
              top: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFF4D67),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'LIVE',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (screen != null)
              Positioned(
                left: 12,
                bottom: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.desktop_windows_rounded, color: Colors.white, size: 14),
                      SizedBox(width: 6),
                      Text(
                        'PC screen',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
            if (camera == null && screen == null)
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StageEmptyState extends StatelessWidget {
  const _StageEmptyState({
    required this.hostName,
    required this.isHost,
    required this.isDesktopCompanion,
  });

  final String hostName;
  final bool isHost;
  final bool isDesktopCompanion;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.terminal_rounded, color: Colors.white70, size: 44),
          const SizedBox(height: 12),
          Text(
            isHost && isDesktopCompanion
                ? 'Share your PC screen to bring the stream live'
                : 'Waiting for $hostName to start the stream',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'The host controls the camera and screen sharing. Video appears here for everyone in the room.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, height: 1.35),
          ),
        ],
      ),
    );
  }
}

class _HostBroadcastControls extends StatelessWidget {
  const _HostBroadcastControls({
    required this.isDesktopCompanion,
    required this.cameraEnabled,
    required this.microphoneEnabled,
    required this.screenSharing,
    required this.screenPaused,
    required this.screenShareDuration,
    required this.formatDuration,
    required this.onCamera,
    required this.onMicrophone,
    required this.onScreenShare,
    required this.onStopScreenShare,
  });

  final bool isDesktopCompanion;
  final bool cameraEnabled;
  final bool microphoneEnabled;
  final bool screenSharing;
  final bool screenPaused;
  final Duration screenShareDuration;
  final String Function(Duration) formatDuration;
  final VoidCallback onCamera;
  final VoidCallback onMicrophone;
  final VoidCallback onScreenShare;
  final VoidCallback onStopScreenShare;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final status = screenSharing
        ? 'PC screen is live'
        : screenPaused
            ? 'Screen sharing is paused'
            : isDesktopCompanion
                ? 'Your desktop is not being shared'
                : 'Camera stream controls';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                status,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: screenSharing ? const Color(0xFFD34D69) : colors.onSurfaceVariant,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (screenSharing || screenPaused)
              Text(
                formatDuration(screenShareDuration),
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                    ),
              ),
          ],
        ),
        const SizedBox(height: 7),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _ControlPill(
              icon: cameraEnabled ? Icons.videocam_rounded : Icons.videocam_off_rounded,
              label: cameraEnabled ? 'Camera on' : 'Camera off',
              selected: cameraEnabled,
              onTap: onCamera,
            ),
            _ControlPill(
              icon: microphoneEnabled ? Icons.mic_rounded : Icons.mic_off_rounded,
              label: microphoneEnabled ? 'Mic on' : 'Mic off',
              selected: microphoneEnabled,
              onTap: onMicrophone,
            ),
            if (isDesktopCompanion)
              FilledButton.icon(
                onPressed: onScreenShare,
                icon: Icon(
                  screenSharing ? Icons.pause_rounded : Icons.screen_share_rounded,
                  size: 17,
                ),
                label: Text(
                  screenSharing
                      ? 'Pause sharing'
                      : screenPaused
                          ? 'Resume sharing'
                          : 'Share PC screen',
                ),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            if (isDesktopCompanion && screenSharing)
              TextButton(
                onPressed: onStopScreenShare,
                child: const Text('Stop'),
              ),
          ],
        ),
        if (isDesktopCompanion)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              'Choose Entire screen in the browser picker. Pause before opening private tabs or sensitive information.',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.3,
              ),
            ),
          ),
      ],
    );
  }
}

class _ControlPill extends StatelessWidget {
  const _ControlPill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 16),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        foregroundColor: selected ? colors.primary : colors.onSurfaceVariant,
        side: BorderSide(color: selected ? colors.primary : colors.outlineVariant),
      ),
    );
  }
}

class _LivePill extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: const Color(0xFFFFE8ED),
      borderRadius: BorderRadius.circular(30),
    ),
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, color: Color(0xFFD34D69), size: 7),
        SizedBox(width: 5),
        Text(
          'LIVE',
          style: TextStyle(
            color: Color(0xFFB52F50),
            fontSize: 10,
            fontWeight: FontWeight.w900,
            letterSpacing: .8,
          ),
        ),
      ],
    ),
  );
}

class _RoomChat extends StatefulWidget {
  const _RoomChat({
    required this.stream,
    required this.controller,
    required this.sending,
    required this.ended,
    required this.currentUserId,
    required this.hostId,
    required this.participants,
    required this.viewerCount,
    required this.onFetchLikedMessages,
    required this.onSend,
    required this.onToggleLike,
    required this.onPin,
    required this.onDelete,
  });

  final Stream<List<Map<String, dynamic>>> stream;
  final TextEditingController controller;
  final bool sending;
  final bool ended;
  final String currentUserId;
  final String hostId;
  final List<DeveloperSessionParticipant> participants;
  final int viewerCount;
  final Future<Set<String>> Function() onFetchLikedMessages;
  final VoidCallback onSend;
  final Future<bool> Function(String messageId) onToggleLike;
  final Future<void> Function(String messageId, bool pinned) onPin;
  final Future<void> Function(String messageId) onDelete;

  @override
  State<_RoomChat> createState() => _RoomChatState();
}

class _RoomChatState extends State<_RoomChat> {
  final Set<String> _likedMessageIds = <String>{};
  final Set<String> _busyMessageIds = <String>{};
  bool _likesLoaded = false;

  static const _quickReactions = ['👏', '🔥', '❤️', '👍'];

  @override
  void initState() {
    super.initState();
    unawaited(_loadLikedMessages());
  }

  Future<void> _loadLikedMessages() async {
    try {
      final likedIds = await widget.onFetchLikedMessages();
      if (!mounted) return;
      setState(() {
        _likedMessageIds
          ..clear()
          ..addAll(likedIds);
        _likesLoaded = true;
      });
    } catch (_) {
      // Keep chat readable when the reaction state cannot be loaded.
    }
  }

  Future<void> _toggleLike(String messageId) async {
    if (!_likesLoaded || !_busyMessageIds.add(messageId)) return;
    setState(() {});
    try {
      final liked = await widget.onToggleLike(messageId);
      if (!mounted) return;
      setState(() {
        if (liked) {
          _likedMessageIds.add(messageId);
        } else {
          _likedMessageIds.remove(messageId);
        }
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update this reaction.')),
        );
      }
    } finally {
      _busyMessageIds.remove(messageId);
      if (mounted) setState(() {});
    }
  }

  Future<void> _togglePin(String messageId, bool pinned) async {
    try {
      await widget.onPin(messageId, !pinned);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update the pinned message.')),
        );
      }
    }
  }

  Future<void> _delete(String messageId) async {
    try {
      await widget.onDelete(messageId);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This message could not be removed.')),
        );
      }
    }
  }

  DeveloperSessionParticipant? _participant(String userId) {
    for (final participant in widget.participants) {
      if (participant.userId == userId) return participant;
    }
    return null;
  }

  void _insertReaction(String emoji) {
    if (widget.ended) return;
    final value = widget.controller.value;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    final start = selection.start.clamp(0, value.text.length).toInt();
    final end = selection.end.clamp(start, value.text.length).toInt();
    final text = value.text.replaceRange(start, end, emoji);
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
  }

  String _messageTime(dynamic rawValue) {
    final createdAt = DateTime.tryParse(rawValue?.toString() ?? '')?.toLocal();
    if (createdAt == null) return '';
    final difference = DateTime.now().difference(createdAt);
    if (difference.inSeconds < 45) return 'now';
    if (difference.inMinutes < 60) return '${difference.inMinutes}m';
    if (difference.inHours < 24) return '${difference.inHours}h';
    return '${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final currentUser = _participant(widget.currentUserId);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(3, 9, 3, 7),
          child: Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: widget.ended ? colors.outline : colors.error,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                widget.ended ? 'CHAT CLOSED' : 'LIVE CHAT',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: .8,
                  color: widget.ended ? colors.onSurfaceVariant : colors.error,
                ),
              ),
              const Spacer(),
              Icon(
                Icons.visibility_outlined,
                size: 15,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 5),
              Text(
                '${widget.viewerCount} watching',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: colors.outlineVariant),
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: widget.stream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      'Live chat could not be loaded. Reconnect to try again.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                );
              }

              final messages = snapshot.data!;
              if (messages.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.forum_outlined,
                          size: 30,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(height: 9),
                        Text(
                          widget.ended
                              ? 'This conversation has ended.'
                              : 'The room is quiet.',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.ended
                              ? 'Messages are available to read above.'
                              : 'Start the conversation with a question or an idea.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              Map<String, dynamic>? pinnedMessage;
              for (final message in messages) {
                if (message['is_pinned'] == true) {
                  pinnedMessage = message;
                  break;
                }
              }

              return Column(
                children: [
                  if (pinnedMessage != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(7, 8, 7, 3),
                      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer.withValues(alpha: .58),
                        border: Border.all(
                          color: colors.primary.withValues(alpha: .16),
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.push_pin_rounded,
                            size: 16,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'PINNED BY HOST',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.primary,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: .55,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  pinnedMessage['body']?.toString() ?? '',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurface,
                                    height: 1.35,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(5, 4, 5, 8),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final message = messages[index];
                        final messageId = message['id'] as String? ?? '';
                        final body = message['body'] as String? ?? '';
                        final senderId = message['sender_id'] as String? ?? '';
                        final participant = _participant(senderId);
                        final senderName = participant?.displayName ?? 'Developer';
                        final senderUsername = participant?.username ?? '';
                        final avatarUrl = participant?.avatarUrl;
                        final isHostMessage = senderId == widget.hostId;
                        final isOwnMessage = senderId == widget.currentUserId;
                        final isPinned = message['is_pinned'] == true;
                        final likeCount = (message['like_count'] as num?)?.toInt() ?? 0;
                        final canDelete = isOwnMessage ||
                            widget.currentUserId == widget.hostId;

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: isOwnMessage
                                  ? colors.primaryContainer.withValues(alpha: .24)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(8, 8, 6, 7),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CircleAvatar(
                                    radius: 16,
                                    backgroundColor: colors.surfaceContainerHighest,
                                    backgroundImage: avatarUrl == null ||
                                            avatarUrl.isEmpty
                                        ? null
                                        : NetworkImage(avatarUrl),
                                    child: avatarUrl == null || avatarUrl.isEmpty
                                        ? Text(
                                            senderName.trim().isEmpty
                                                ? 'D'
                                                : senderName.trim()[0].toUpperCase(),
                                            style: theme.textTheme.labelMedium?.copyWith(
                                              color: colors.onSurfaceVariant,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          spacing: 5,
                                          runSpacing: 2,
                                          children: [
                                            Text(
                                              senderUsername.isEmpty
                                                  ? senderName
                                                  : '@$senderUsername',
                                              style: theme.textTheme.labelMedium?.copyWith(
                                                fontWeight: FontWeight.w900,
                                                color: isHostMessage
                                                    ? colors.primary
                                                    : colors.onSurface,
                                              ),
                                            ),
                                            if (isHostMessage)
                                              const _ChatRoleBadge(
                                                label: 'HOST',
                                                icon: Icons.campaign_rounded,
                                              ),
                                            if (isOwnMessage && !isHostMessage)
                                              const _ChatRoleBadge(
                                                label: 'YOU',
                                                icon: Icons.person_rounded,
                                              ),
                                            Text(
                                              _messageTime(message['created_at']),
                                              style: theme.textTheme.labelSmall?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          body,
                                          style: theme.textTheme.bodySmall?.copyWith(
                                            height: 1.4,
                                            color: colors.onSurface,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Row(
                                          children: [
                                            InkWell(
                                              onTap: messageId.isEmpty ||
                                                      !_likesLoaded ||
                                                      _busyMessageIds.contains(messageId)
                                                  ? null
                                                  : () => _toggleLike(messageId),
                                              borderRadius: BorderRadius.circular(18),
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 5,
                                                  vertical: 4,
                                                ),
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      _likedMessageIds.contains(messageId)
                                                          ? Icons.thumb_up_rounded
                                                          : Icons.thumb_up_alt_outlined,
                                                      size: 14,
                                                      color: _likedMessageIds.contains(messageId)
                                                          ? colors.primary
                                                          : colors.onSurfaceVariant,
                                                    ),
                                                    if (likeCount > 0) ...[
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        '$likeCount',
                                                        style: theme.textTheme.labelSmall?.copyWith(
                                                          color: colors.onSurfaceVariant,
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            ),
                                            if (isPinned) ...[
                                              const SizedBox(width: 7),
                                              Icon(
                                                Icons.push_pin_rounded,
                                                size: 12,
                                                color: colors.primary,
                                              ),
                                              const SizedBox(width: 3),
                                              Text(
                                                'Pinned',
                                                style: theme.textTheme.labelSmall?.copyWith(
                                                  color: colors.primary,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (canDelete || widget.currentUserId == widget.hostId)
                                    PopupMenuButton<String>(
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      iconSize: 17,
                                      tooltip: 'Message actions',
                                      onSelected: (action) {
                                        if (action == 'pin' || action == 'unpin') {
                                          _togglePin(messageId, isPinned);
                                        } else if (action == 'delete') {
                                          _delete(messageId);
                                        }
                                      },
                                      itemBuilder: (context) => [
                                        if (widget.currentUserId == widget.hostId)
                                          PopupMenuItem(
                                            value: isPinned ? 'unpin' : 'pin',
                                            child: Text(
                                              isPinned ? 'Unpin message' : 'Pin message',
                                            ),
                                          ),
                                        if (canDelete)
                                          const PopupMenuItem(
                                            value: 'delete',
                                            child: Text('Remove message'),
                                          ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        if (!widget.ended)
          Container(
            padding: const EdgeInsets.fromLTRB(7, 5, 7, 5),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(
                top: BorderSide(color: colors.outlineVariant),
              ),
            ),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final emoji in _quickReactions)
                        Padding(
                          padding: const EdgeInsets.only(right: 5),
                          child: InkWell(
                            onTap: () => _insertReaction(emoji),
                            borderRadius: BorderRadius.circular(18),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              child: Text(
                                emoji,
                                style: const TextStyle(fontSize: 16),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: colors.primaryContainer,
                      backgroundImage: currentUser?.avatarUrl == null ||
                              currentUser!.avatarUrl!.isEmpty
                          ? null
                          : NetworkImage(currentUser.avatarUrl!),
                      child: currentUser?.avatarUrl == null ||
                              currentUser!.avatarUrl!.isEmpty
                          ? Text(
                              currentUser?.displayName.trim().isNotEmpty == true
                                  ? currentUser!.displayName.trim().characters.first.toUpperCase()
                                  : 'D',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onPrimaryContainer,
                                fontWeight: FontWeight.w900,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: widget.controller,
                        minLines: 1,
                        maxLines: 3,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => widget.onSend(),
                        decoration: InputDecoration(
                          hintText: 'Chat with everyone…',
                          filled: true,
                          fillColor: colors.surfaceContainerLow,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 9,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide(color: colors.outlineVariant),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide(color: colors.outlineVariant),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    IconButton.filled(
                      tooltip: 'Send message',
                      onPressed: widget.sending ? null : widget.onSend,
                      icon: widget.sending
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_rounded, size: 18),
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              border: Border(
                top: BorderSide(color: colors.outlineVariant),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.lock_outline_rounded,
                    size: 16, color: colors.onSurfaceVariant),
                const SizedBox(width: 7),
                Text(
                  'This room has ended. Chat is read-only.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ChatRoleBadge extends StatelessWidget {
  const _ChatRoleBadge({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: label == 'HOST'
            ? colors.primaryContainer
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 10,
            color: label == 'HOST' ? colors.primary : colors.onSurfaceVariant,
          ),
          const SizedBox(width: 3),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontSize: 9,
              letterSpacing: .3,
              fontWeight: FontWeight.w900,
              color: label == 'HOST' ? colors.primary : colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SharedCodeWorkspace extends StatelessWidget {
  const _SharedCodeWorkspace({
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
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 9, 2, 7),
          child: Row(
            children: [
              Icon(Icons.code_rounded, color: colors.primary, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      '${session.programmingLanguage} · v${session.codeVersion} · $syncLabel',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (canEdit)
                TextButton(
                  onPressed: onSyncNow,
                  child: const Text('Sync now'),
                ),
            ],
          ),
        ),
        Expanded(
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            enabled: canEdit && session.isLive,
            expands: true,
            minLines: null,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            textAlignVertical: TextAlignVertical.top,
            onChanged: onChanged,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 13,
              height: 1.45,
            ),
            decoration: InputDecoration(
              hintText: canEdit
                  ? '// Share a code snippet or keep the working notes here…'
                  : 'The host has not shared code yet.',
              alignLabelWithHint: true,
              filled: true,
              fillColor: colors.surfaceContainerLow,
              contentPadding: const EdgeInsets.all(13),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
                borderSide: BorderSide(color: colors.outlineVariant),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
                borderSide: BorderSide(color: colors.outlineVariant),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RoomMessage extends StatelessWidget {
  const _RoomMessage({
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.loading = false,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading)
              const CircularProgressIndicator()
            else
              Icon(Icons.sensors_off_rounded, size: 38, color: colors.primary),
            const SizedBox(height: 13),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 14),
              FilledButton(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
