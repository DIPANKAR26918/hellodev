import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';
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
  final _messageController = TextEditingController();
  final _codeController = TextEditingController();
  final _codeFocus = FocusNode();

  CollaborationRepository? _repository;
  Room? _room;
  EventsListener<RoomEvent>? _roomEvents;
  StreamSubscription<List<Map<String, dynamic>>>? _sessionSubscription;
  Stream<List<Map<String, dynamic>>>? _messagesStream;
  Timer? _saveTimer;
  Timer? _clockTimer;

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
    _repository = ref.read(collaborationRepositoryProvider);
    unawaited(_joinRoom());
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _clockTimer?.cancel();
    unawaited(_sessionSubscription?.cancel() ?? Future<void>.value());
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
    try {
      final session = await ref.read(
        developerSessionProvider(widget.sessionId).future,
      );
      if (!session.isLive) {
        throw StateError('This Live Studio session has already ended.');
      }
      await repository.joinSession(widget.sessionId);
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

  void _onSessionRows(List<Map<String, dynamic>> rows) {
    if (!mounted || rows.isEmpty) return;
    final row = rows.first;
    if (row['status'] == 'ended') {
      if (_sessionEnded) return;
      _sessionEnded = true;
      _saveTimer?.cancel();
      _clockTimer?.cancel();
      setState(() {
        _joined = false;
        _joining = false;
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
    final room = _room;
    if (room?.localParticipant == null || !_isHost) return;
    try {
      await room.localParticipant!.setCameraEnabled(!_cameraEnabled);
      if (mounted) setState(() => _cameraEnabled = !_cameraEnabled);
    } catch (error) {
      _showMessage('Could not change camera state. Check browser or device permission.');
    }
  }

  Future<void> _toggleMicrophone() async {
    final room = _room;
    if (room?.localParticipant == null || !_isHost) return;
    try {
      await room.localParticipant!.setMicrophoneEnabled(!_microphoneEnabled);
      if (mounted) setState(() => _microphoneEnabled = !_microphoneEnabled);
    } catch (_) {
      _showMessage('Could not change microphone state. Check browser or device permission.');
    }
  }

  Future<void> _toggleScreenShare() async {
    final room = _room;
    if (room?.localParticipant == null || !_isHost || !_isDesktopWeb) return;

    if (_screenSharing) {
      try {
        await room.localParticipant!.setScreenShareEnabled(false);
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
      await room.localParticipant!.setScreenShareEnabled(true);
      if (mounted) {
        setState(() {
          _screenSharing = true;
          _screenPaused = false;
          _screenShareStartedAt = DateTime.now();
        });
      }
    } catch (error) {
      _showMessage(
        'Screen sharing was not started. Choose a screen in the browser permission window and allow capture.',
      );
    }
  }

  Future<void> _stopScreenShare() async {
    final room = _room;
    if (room?.localParticipant == null || !_screenSharing) return;
    try {
      await room.localParticipant!.setScreenShareEnabled(false);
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
      await _room?.localParticipant?.setCameraEnabled(false);
      await _room?.localParticipant?.setMicrophoneEnabled(false);
      await repository.endSession(widget.sessionId);
      _sessionEnded = true;
      _clockTimer?.cancel();
      await _room?.disconnect();
      ref.invalidate(developerSessionProvider(widget.sessionId));
      if (mounted) {
        _showMessage('Your live session has ended.');
        setState(() => _ending = false);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _ending = false);
        _showMessage('Could not end the session. Try again.');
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
          if (!session.isLive) {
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
              _codeController.text != session.codeContent) {
            _codeController.text = session.codeContent;
            _codeVersion = session.codeVersion;
          }
          return _buildLiveStudio(session, room, repository);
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
        final mediaHeight = compact
            ? (constraints.maxHeight * 0.40).clamp(190.0, 340.0)
            : (constraints.maxHeight * 0.48).clamp(260.0, 520.0);

        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                              onSend: _sendMessage,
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
    final colors = Theme.of(context).colorScheme;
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

class _RoomChat extends StatelessWidget {
  const _RoomChat({
    required this.stream,
    required this.controller,
    required this.sending,
    required this.ended,
    required this.onSend,
  });

  final Stream<List<Map<String, dynamic>>> stream;
  final TextEditingController controller;
  final bool sending;
  final bool ended;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Column(
      children: [
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: stream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    'Chat could not be loaded.',
                    style: TextStyle(color: colors.onSurfaceVariant),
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
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      'No messages yet. Share a question or a useful observation with the room.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(4, 9, 4, 12),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final message = messages[index];
                  final body = message['body'] as String? ?? '';
                  final senderId = message['sender_id'] as String? ?? '';
                  final createdAt = DateTime.tryParse(
                    message['created_at']?.toString() ?? '',
                  )?.toLocal();
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 14,
                          backgroundColor: colors.primaryContainer,
                          child: Icon(
                            Icons.code_rounded,
                            size: 15,
                            color: colors.primary,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      senderId.length > 8
                                          ? 'Developer ${senderId.substring(0, 8)}'
                                          : 'Developer',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                  if (createdAt != null)
                                    Text(
                                      '${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}',
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(body, style: theme.textTheme.bodySmall),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
        if (!ended)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 7, 0, 2),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      minLines: 1,
                      maxLines: 3,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => onSend(),
                      decoration: const InputDecoration(
                        hintText: 'Message the room',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Send message',
                    onPressed: sending ? null : onSend,
                    icon: sending
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
      ],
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
