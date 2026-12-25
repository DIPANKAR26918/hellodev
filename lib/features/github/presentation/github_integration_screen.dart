import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart' as launcher;

import '../../../app/layout/app_adaptive_modal.dart';
import '../../../app/layout/app_responsive.dart';
import '../../../app/router/app_routes.dart';
import '../../../core/config/app_config.dart';
import '../../../core/providers/supabase_client_provider.dart';
import '../../build/presentation/build_hub_screen.dart';
import '../application/github_providers.dart';
import '../data/github_api_client.dart';
import '../domain/github_models.dart';

class GitHubIntegrationScreen extends ConsumerStatefulWidget {
  const GitHubIntegrationScreen({super.key});

  @override
  ConsumerState<GitHubIntegrationScreen> createState() =>
      _GitHubIntegrationScreenState();
}

class _GitHubIntegrationScreenState
    extends ConsumerState<GitHubIntegrationScreen>
    with WidgetsBindingObserver {
  bool _connecting = false;
  bool _disconnecting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(currentGitHubAccountProvider);
    }
  }

  Future<void> _connect() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null || _connecting) return;

    setState(() => _connecting = true);
    try {
      final started = await client.auth.linkIdentity(
        OAuthProvider.github,
        redirectTo: kIsWeb
            ? '${Uri.base.origin}/auth/complete'
            : AppConfig.authCallbackUrl,
        scopes: 'read:user',
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );
      if (!started && mounted) {
        _showMessage('GitHub connection was not started. Try again.');
      }
    } catch (error) {
      if (mounted) {
        final details = error.toString().toLowerCase();
        final message = details.contains('manual') ||
                details.contains('identity linking')
            ? 'Enable Manual Linking in Supabase Authentication settings, then try again.'
            : 'Could not connect GitHub. Check the GitHub provider configuration and try again.';
        _showMessage(message);
      }
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _disconnect(GitHubAccount account) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null || _disconnecting) return;

    final List<UserIdentity> identities;
    try {
      identities = await client.auth.getUserIdentities();
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not check your connected sign-in methods.');
      return;
    }

    if (!mounted) return;
    if (identities.length <= 1) {
      _showMessage(
        'Add another sign-in method before disconnecting GitHub, so you do not lose access to your account.',
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Disconnect GitHub?'),
        content: const Text(
          'Your public repositories will no longer be available to import until you connect GitHub again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep connected'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _disconnecting = true);
    try {
      await client.auth.unlinkIdentity(account.identity);
      ref.invalidate(currentGitHubAccountProvider);
      _showMessage('GitHub disconnected.');
    } catch (_) {
      _showMessage('Could not disconnect GitHub. Try again.');
    } finally {
      if (mounted) setState(() => _disconnecting = false);
    }
  }

  Future<void> _refresh(String? username) async {
    ref.invalidate(currentGitHubAccountProvider);
    if (username != null && username.isNotEmpty) {
      ref.invalidate(gitHubRepositoriesProvider(username));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(currentGitHubAccountProvider);
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: AppResponsive.isDesktopWeb(context) ? 1200 : 900),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 15, 18, 10),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back to profile',
                    onPressed: () => context.pop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'GitHub integration',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.35,
                          ),
                        ),
                        Text(
                          'Bring your real projects into HelloDev.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh connection',
                    onPressed: () => _refresh(null),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: account.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(),
                ),
                error: (error, stackTrace) => _ErrorState(
                  message: 'Could not check your GitHub connection.',
                  onRetry: () => ref.invalidate(currentGitHubAccountProvider),
                ),
                data: (value) => value == null
                    ? _NotConnectedState(
                        isConnecting: _connecting,
                        onConnect: _connect,
                      )
                    : _ConnectedState(
                        account: value,
                        isDisconnecting: _disconnecting,
                        onDisconnect: () => _disconnect(value),
                        onRefresh: () => _refresh(value.username),
                        onImport: _importRepository,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _importRepository(GitHubRepository repository) async {
    await AppAdaptiveModal.show<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => CreateProjectSheet(
        initialTitle: repository.suggestedProjectTitle,
        initialSummary: repository.suggestedProjectSummary,
        initialDescription: repository.description ?? '',
        initialTechStack: repository.suggestedTechStack,
        initialRepositoryUrl: repository.htmlUrl,
        initialDemoUrl: repository.homepageUrl ?? '',
        onCreated: (projectId) {
          if (!mounted) return;
          _showMessage('Repository added to your Builder Space.');
          context.go(AppRoutes.explore);
        },
      ),
    );
  }
}

class _NotConnectedState extends StatelessWidget {
  const _NotConnectedState({
    required this.isConnecting,
    required this.onConnect,
  });

  final bool isConnecting;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 36),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  Icons.code_rounded,
                  size: 29,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(height: 19),
              Text(
                'Connect your GitHub account',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.55,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Link the GitHub account you own. HelloDev will use its public profile to show your repositories so you can turn real work into collaborative Builder Space projects.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: isConnecting ? null : onConnect,
                icon: isConnecting
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.link_rounded, size: 18),
                label: Text(
                  isConnecting ? 'Opening GitHub…' : 'Connect GitHub',
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Only public repositories are listed. HelloDev does not request access to private repositories or store a GitHub access token.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ConnectedState extends ConsumerWidget {
  const _ConnectedState({
    required this.account,
    required this.isDisconnecting,
    required this.onDisconnect,
    required this.onRefresh,
    required this.onImport,
  });

  final GitHubAccount account;
  final bool isDisconnecting;
  final VoidCallback onDisconnect;
  final Future<void> Function() onRefresh;
  final ValueChanged<GitHubRepository> onImport;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final username = account.username;
    final repositories = username == null
        ? null
        : ref.watch(gitHubRepositoriesProvider(username));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
          child: Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 25,
                  backgroundColor: colors.surfaceContainerHighest,
                  foregroundImage: account.avatarUrl == null
                      ? null
                      : NetworkImage(account.avatarUrl!),
                  child: account.avatarUrl == null
                      ? Icon(
                          Icons.person_rounded,
                          color: colors.onSurfaceVariant,
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.displayName ?? 'GitHub account connected',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        username == null
                            ? 'Username unavailable'
                            : '@$username',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'CONNECTED',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onPrimaryContainer,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Public repositories',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: username == null ? null : onRefresh,
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: const Text('Refresh'),
              ),
              PopupMenuButton<String>(
                tooltip: 'GitHub connection options',
                onSelected: (value) {
                  if (value == 'disconnect') onDisconnect();
                  if (value == 'profile' && account.profileUrl != null) {
                    launcher.launchUrl(
                      Uri.parse(account.profileUrl!),
                      mode: launcher.LaunchMode.externalApplication,
                    );
                  }
                },
                itemBuilder: (context) => [
                  if (account.profileUrl != null)
                    const PopupMenuItem(
                      value: 'profile',
                      child: Text('Open GitHub profile'),
                    ),
                  PopupMenuItem(
                    value: 'disconnect',
                    enabled: !isDisconnecting,
                    child: Text(
                      isDisconnecting ? 'Disconnecting…' : 'Disconnect GitHub',
                    ),
                  ),
                ],
                icon: const Icon(Icons.more_horiz_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: username == null
              ? _ErrorState(
                  message:
                      'The connected identity did not include a GitHub username. Reconnect GitHub and try again.',
                  onRetry: () => ref.invalidate(currentGitHubAccountProvider),
                )
              : repositories!.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator(),
                  ),
                  error: (error, stackTrace) => _ErrorState(
                    message: error is GitHubApiException
                        ? error.message
                        : 'Could not load public repositories.',
                    onRetry: () =>
                        ref.invalidate(gitHubRepositoriesProvider(username)),
                  ),
                  data: (items) => items.isEmpty
                      ? const _EmptyRepositories()
                      : RefreshIndicator(
                          onRefresh: onRefresh,
                          child: AppResponsive.isDesktopWeb(context)
                              ? GridView.builder(
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 26),
                                  gridDelegate:
                                      const SliverGridDelegateWithMaxCrossAxisExtent(
                                        maxCrossAxisExtent: 560,
                                        mainAxisExtent: 238,
                                        crossAxisSpacing: 13,
                                        mainAxisSpacing: 13,
                                      ),
                                  itemCount: items.length,
                                  itemBuilder: (context, index) =>
                                      _RepositoryCard(
                                        repository: items[index],
                                        onImport: () => onImport(items[index]),
                                      ),
                                )
                              : ListView.separated(
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 26),
                                  itemCount: items.length,
                                  separatorBuilder: (_, index) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, index) => _RepositoryCard(
                                    repository: items[index],
                                    onImport: () => onImport(items[index]),
                                  ),
                                ),
                        ),
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Text(
            'Private repositories are not requested or shown. GitHub data is fetched from its public API when you open this page.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

class _RepositoryCard extends StatelessWidget {
  const _RepositoryCard({
    required this.repository,
    required this.onImport,
  });

  final GitHubRepository repository;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.folder_outlined, color: colors.primary, size: 20),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  repository.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (repository.isFork)
                Text(
                  'FORK',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            repository.description?.isNotEmpty == true
                ? repository.description!
                : 'No repository description yet.',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 11),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              if (repository.language != null)
                _RepositoryMetric(
                  icon: Icons.circle,
                  label: repository.language!,
                ),
              _RepositoryMetric(
                icon: Icons.star_outline_rounded,
                label: repository.stars.toString(),
              ),
              _RepositoryMetric(
                icon: Icons.call_split_rounded,
                label: repository.forks.toString(),
              ),
              if (repository.updatedAt != null)
                _RepositoryMetric(
                  icon: Icons.schedule_rounded,
                  label: 'Updated ${repository.updatedAt!.toLocal().toIso8601String().split('T').first}',
                ),
            ],
          ),
          if (repository.suggestedTechStack.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final topic in repository.suggestedTechStack.take(5))
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      child: Text(
                        topic,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => launcher.launchUrl(
                    Uri.parse(repository.htmlUrl),
                    mode: launcher.LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: const Text('View on GitHub'),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onImport,
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Import to Build'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RepositoryMetric extends StatelessWidget {
  const _RepositoryMetric({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: colors.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _EmptyRepositories extends StatelessWidget {
  const _EmptyRepositories();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(28),
      children: [
        const SizedBox(height: 34),
        Icon(
          Icons.folder_open_outlined,
          color: colors.onSurfaceVariant,
          size: 42,
        ),
        const SizedBox(height: 12),
        Text(
          'No public repositories found.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'Public repositories you own will appear here.',
          textAlign: TextAlign.center,
          style: TextStyle(color: colors.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(28),
      children: [
        const SizedBox(height: 42),
        Icon(
          Icons.cloud_off_outlined,
          color: colors.onSurfaceVariant,
          size: 38,
        ),
        const SizedBox(height: 12),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(color: colors.onSurfaceVariant, height: 1.4),
        ),
        const SizedBox(height: 12),
        Center(
          child: TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ),
      ],
    );
  }
}
