import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../application/developer_platform_providers.dart';
import '../data/developer_platform_repository.dart';
import '../domain/coding_platform_connector.dart';
import '../domain/developer_platform.dart';

class CodingPlatformConnectionsScreen extends ConsumerStatefulWidget {
  const CodingPlatformConnectionsScreen({
    super.key,
    this.oauthStatus,
    this.oauthPlatform,
  });

  /// Result supplied by the provider's OAuth callback deep link.
  final String? oauthStatus;
  final String? oauthPlatform;

  @override
  ConsumerState<CodingPlatformConnectionsScreen> createState() =>
      _CodingPlatformConnectionsScreenState();
}

class _CodingPlatformConnectionsScreenState
    extends ConsumerState<CodingPlatformConnectionsScreen>
    with WidgetsBindingObserver {
  String? _pendingPlatform;
  String? _busyPlatform;
  bool _checkingPending = false;

  String? _handledOAuthReturn;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.oauthStatus != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleOAuthReturn());
    }
  }

  @override
  void didUpdateWidget(CodingPlatformConnectionsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.oauthStatus != oldWidget.oauthStatus ||
        widget.oauthPlatform != oldWidget.oauthPlatform) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleOAuthReturn());
    }
  }

  void _handleOAuthReturn() {
    if (!mounted) return;
    final status = widget.oauthStatus;
    if (status == null || status.isEmpty) return;
    final platform = widget.oauthPlatform;
    final resultKey = '$status:${platform ?? ''}';
    if (_handledOAuthReturn == resultKey) return;
    _handledOAuthReturn = resultKey;

    if (status == 'success' &&
        platform != null &&
        codingPlatformConnectorFor(platform)?.canConnect == true) {
      setState(() => _pendingPlatform = platform);
      unawaited(_completePendingConnection());
      return;
    }

    setState(() => _pendingPlatform = null);
    if (status == 'cancelled') {
      _showMessage('Connection cancelled. No account was linked.');
    } else if (status == 'expired') {
      _showMessage('This approval link expired. Start the connection again.');
    } else {
      _showMessage('Could not complete this connection. Please try again.');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _pendingPlatform != null &&
        !_checkingPending) {
      unawaited(_completePendingConnection());
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<DeveloperPlatformRepository> _repository() async {
    final repository = ref.read(developerPlatformRepositoryProvider);
    if (repository == null) {
      throw StateError('Sign in to HelloDev before connecting an account.');
    }
    return repository;
  }

  Future<void> _connect(CodingPlatformConnector connector) async {
    if (!connector.canConnect) {
      _showMessage(
        connector.availabilityReason ?? 'This provider cannot be connected yet.',
      );
      return;
    }
    if (_busyPlatform != null) return;
    setState(() {
      _busyPlatform = connector.platform;
      _pendingPlatform = connector.platform;
    });

    try {
      final repository = await _repository();
      final authorizationUri =
          await repository.startOAuthConnection(connector.platform);
      final opened = await launchUrl(
        authorizationUri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        throw StateError('Could not open ${connector.name} sign-in.');
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _pendingPlatform = null;
          _busyPlatform = null;
        });
      }
      _showMessage(error.toString().replaceFirst('Bad state: ', ''));
      return;
    }

    if (mounted) setState(() => _busyPlatform = null);
    _showMessage(
      'Approve access in your browser. HelloDev will reopen here automatically.',
    );
  }

  Future<void> _completePendingConnection() async {
    final platform = _pendingPlatform;
    if (platform == null || _checkingPending) return;
    setState(() => _checkingPending = true);

    try {
      await Future<void>.delayed(const Duration(milliseconds: 700));
      final repository = await _repository();
      final accounts = await repository.fetchMyAccounts();
      DeveloperPlatformAccount? account;
      for (final item in accounts) {
        if (item.platform == platform) {
          account = item;
          break;
        }
      }

      if (account == null || !account.ownershipVerified) {
        if (mounted) {
          setState(() => _pendingPlatform = null);
          _showMessage(
            'The provider did not finish authorization. Connect again to retry.',
          );
        }
        return;
      }

      if (mounted) {
        setState(() {
          _pendingPlatform = null;
          _busyPlatform = platform;
        });
      }

      String? syncError;
      try {
        await repository.syncAccounts({platform: account.handle});
      } catch (error) {
        syncError = error.toString().replaceFirst('Bad state: ', '');
      }

      ref.invalidate(developerPlatformAccountsProvider);
      ref.invalidate(developerRankSnapshotProvider);
      if (!mounted) return;
      _showMessage(
        syncError == null
            ? '${codingPlatformConnectorFor(platform)?.name ?? 'Account'} connected and stats synced.'
            : 'Account connected. Stats could not sync: $syncError',
      );
    } catch (error) {
      if (mounted) {
        setState(() => _pendingPlatform = null);
      }
      _showMessage(error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) {
        setState(() {
          _checkingPending = false;
          _busyPlatform = null;
        });
      }
    }
  }

  Future<void> _refreshAccount(
    CodingPlatformConnector connector,
    DeveloperPlatformAccount account,
  ) async {
    if (_busyPlatform != null) return;
    setState(() => _busyPlatform = connector.platform);
    try {
      final repository = await _repository();
      await repository.syncAccounts({connector.platform: account.handle});
      ref.invalidate(developerPlatformAccountsProvider);
      ref.invalidate(developerRankSnapshotProvider);
      _showMessage('${connector.name} stats refreshed.');
    } catch (error) {
      _showMessage(error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _busyPlatform = null);
    }
  }

  Future<void> _disconnect(CodingPlatformConnector connector) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Disconnect ${connector.name}?'),
        content: const Text(
          'HelloDev will remove this linked account and its synced platform stats. Your account on the provider will not be affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busyPlatform != null) return;

    setState(() => _busyPlatform = connector.platform);
    try {
      final repository = await _repository();
      await repository.disconnectPlatform(connector.platform);
      ref.invalidate(developerPlatformAccountsProvider);
      ref.invalidate(developerRankSnapshotProvider);
      _showMessage('${connector.name} disconnected.');
    } catch (error) {
      _showMessage(error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _busyPlatform = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(developerPlatformAccountsProvider);
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Coding account connections')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: accounts.when(
            loading: () => const Center(
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
            error: (error, stackTrace) => ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Could not load connected accounts.',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () =>
                        ref.invalidate(developerPlatformAccountsProvider),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Retry'),
                  ),
                ),
              ],
            ),
            data: (items) {
              final linked = {
                for (final item in items) item.platform: item,
              };
              return ListView(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
                children: [
                  Text(
                    'Connect your accounts',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      letterSpacing: -.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Connect through the provider’s own approval page. If you are already signed in there, you can approve without logging in again.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.shield_outlined, color: colors.primary, size: 21),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'What HelloDev can access',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Only your account identity and public coding activity are shared. HelloDev cannot publish, edit or change anything on your provider account, and never receives your password.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  for (final connector in codingPlatformConnectors) ...[
                    _ConnectorCard(
                      connector: connector,
                      account: linked[connector.platform],
                      busy: _busyPlatform == connector.platform,
                      waiting: _pendingPlatform == connector.platform,
                      checking: _checkingPending &&
                          _pendingPlatform == connector.platform,
                      onConnect: () => _connect(connector),
                      onRefresh: (account) =>
                          _refreshAccount(connector, account),
                      onDisconnect: () => _disconnect(connector),
                    ),
                    const SizedBox(height: 11),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'Only provider-verified accounts can contribute to your HelloDev developer score.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ConnectorCard extends StatelessWidget {
  const _ConnectorCard({
    required this.connector,
    required this.account,
    required this.busy,
    required this.waiting,
    required this.checking,
    required this.onConnect,
    required this.onRefresh,
    required this.onDisconnect,
  });

  final CodingPlatformConnector connector;
  final DeveloperPlatformAccount? account;
  final bool busy;
  final bool waiting;
  final bool checking;
  final VoidCallback onConnect;
  final ValueChanged<DeveloperPlatformAccount> onRefresh;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final connected = connector.canConnect && account?.ownershipVerified == true;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: connected
              ? colors.primary.withValues(alpha: .35)
              : colors.outlineVariant,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Text(
              connector.mark,
              style: theme.textTheme.titleSmall?.copyWith(
                color: colors.onPrimaryContainer,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        connector.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (connected) ...[
                      const SizedBox(width: 7),
                      Icon(
                        Icons.verified_rounded,
                        size: 15,
                        color: colors.primary,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  connected ? '@${account!.handle}' : connector.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  connected
                      ? account!.metricSummary
                      : connector.permissionSummary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: connected ? colors.primary : colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (!connector.canConnect) ...[
                  const SizedBox(height: 5),
                  Text(
                    connector.availabilityReason!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ],
                if (waiting) ...[
                  const SizedBox(height: 7),
                  Text(
                    'Approve in browser · automatic return enabled',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (busy || checking)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (connected)
            PopupMenuButton<String>(
              tooltip: 'Manage ${connector.name}',
              onSelected: (value) {
                if (value == 'refresh') onRefresh(account!);
                if (value == 'disconnect') onDisconnect();
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'refresh',
                  child: Text('Refresh stats'),
                ),
                PopupMenuItem(
                  value: 'disconnect',
                  child: Text('Disconnect'),
                ),
              ],
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Icon(
                  Icons.more_horiz_rounded,
                  color: colors.onSurfaceVariant,
                ),
              ),
            )
          else if (!connector.canConnect)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                'Unavailable',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton(
                  onPressed: waiting ? null : onConnect,
                  child: Text(account == null ? 'Connect' : 'Verify'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
