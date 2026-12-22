import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/developer_platform_providers.dart';
import '../domain/developer_platform.dart';

class CodingPlatformConnectionsScreen extends ConsumerStatefulWidget {
  const CodingPlatformConnectionsScreen({super.key});

  @override
  ConsumerState<CodingPlatformConnectionsScreen> createState() =>
      _CodingPlatformConnectionsScreenState();
}

class _CodingPlatformConnectionsScreenState
    extends ConsumerState<CodingPlatformConnectionsScreen> {
  String? _linkingPlatform;

  Future<void> _linkPublicProfile({
    required String platform,
    required String label,
    required String hint,
  }) async {
    final controller = TextEditingController();
    final handle = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Link $label profile'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: hint,
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) =>
              Navigator.of(dialogContext).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Verify public profile'),
          ),
        ],
      ),
    );
    final value = handle?.trim() ?? '';
    controller.dispose();
    if (value.isEmpty || !mounted) return;

    setState(() => _linkingPlatform = platform);
    try {
      final repository = ref.read(developerPlatformRepositoryProvider);
      if (repository == null) {
        throw StateError('Sign in to HelloDev before linking an account.');
      }
      await repository.syncAccounts({platform: value});
      ref.invalidate(developerPlatformAccountsProvider);
      ref.invalidate(developerRankSnapshotProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$label public profile linked. Ownership is not verified yet.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.toString().replaceFirst('Bad state: ', ''),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _linkingPlatform = null);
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
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
            children: [
              Text(
                'Connect your developer work',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -.45,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Choose a platform to link its public developer profile. HelloDev never asks for your password on another site.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: colors.secondaryContainer.withValues(alpha: .55),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.verified_user_outlined, color: colors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'A public profile link is not proof that you own the account. HelloDev will not grant verified-contribution rewards from an unverified handle.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          height: 1.4,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Do not have an account yet? Create one on the provider’s official site first, then return here to link it. HelloDev cannot create third-party accounts or reuse another site’s password.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Public profile links',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              accounts.when(
                loading: () => const LinearProgressIndicator(minHeight: 2),
                error: (error, stackTrace) => Text(
                  'Could not load linked profiles. Reopen this screen to retry.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.error,
                  ),
                ),
                data: (items) {
                  final linked = {
                    for (final item in items) item.platform: item,
                  };
                  return Column(
                    children: [
                      _ProviderCard(
                        label: 'Codeforces',
                        mark: 'CF',
                        description:
                            'Link a public handle and sync rating, contests, and recent accepted submissions.',
                        method: 'Public API · read-only',
                        account: linked['codeforces'],
                        busy: _linkingPlatform == 'codeforces',
                        onLink: () => _linkPublicProfile(
                          platform: 'codeforces',
                          label: 'Codeforces',
                          hint: 'Codeforces handle',
                        ),
                      ),
                      const SizedBox(height: 9),
                      _ProviderCard(
                        label: 'Stack Overflow',
                        mark: 'SO',
                        description:
                            'Link your public user ID or profile URL to sync reputation, answers, and questions.',
                        method: 'Stack Exchange API · public profile',
                        account: linked['stackoverflow'],
                        busy: _linkingPlatform == 'stackoverflow',
                        onLink: () => _linkPublicProfile(
                          platform: 'stackoverflow',
                          label: 'Stack Overflow',
                          hint: 'User ID or profile URL',
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 22),
              Text(
                'Provider setup required',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              const _UnavailableProviderCard(
                label: 'CodeChef',
                mark: 'CC',
                detail:
                    'CodeChef has an OAuth/API route, but HelloDev still needs a registered provider client and secure callback credentials before users can authorize it.',
              ),
              const SizedBox(height: 9),
              const _UnavailableProviderCard(
                label: 'LeetCode',
                mark: 'LC',
                detail:
                    'There is no documented public user OAuth/API integration available to HelloDev. An undocumented endpoint is not a reliable or compliant account connection.',
              ),
              const SizedBox(height: 9),
              const _UnavailableProviderCard(
                label: 'GeeksforGeeks',
                mark: 'GFG',
                detail:
                    'No official public account OAuth/API contract is configured. HelloDev will not scrape private account pages or ask for your password.',
              ),
              const SizedBox(height: 9),
              const _UnavailableProviderCard(
                label: 'HackerRank',
                mark: 'HR',
                detail:
                    'The published HackerRank for Work API is intended for enterprise/work accounts, not a general personal coding-profile connection.',
              ),
              const SizedBox(height: 20),
              Text(
                'Why is this different from a single “Connect” button?',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'Each provider controls its own authorization system. HelloDev can use OAuth only after that provider issues app credentials and permits the requested data scopes. Where only public APIs exist, the app can link public statistics but cannot prove account ownership.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProviderCard extends StatelessWidget {
  const _ProviderCard({
    required this.label,
    required this.mark,
    required this.description,
    required this.method,
    required this.account,
    required this.busy,
    required this.onLink,
  });

  final String label;
  final String mark;
  final String description;
  final String method;
  final DeveloperPlatformAccount? account;
  final bool busy;
  final VoidCallback onLink;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final linked = account != null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _ProviderMark(mark: mark),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  linked ? '@${account!.handle}' : description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  linked
                      ? '${account!.metricSummary} · ${account!.ownershipVerified ? 'verified' : 'public profile, not verified'}'
                      : method,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: linked ? colors.primary : colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (busy)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            OutlinedButton(
              onPressed: onLink,
              child: Text(linked ? 'Refresh' : 'Link'),
            ),
        ],
      ),
    );
  }
}

class _UnavailableProviderCard extends StatelessWidget {
  const _UnavailableProviderCard({
    required this.label,
    required this.mark,
    required this.detail,
  });

  final String label;
  final String mark;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ProviderMark(mark: mark),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    Text(
                      'SETUP REQUIRED',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontSize: 9,
                        letterSpacing: .45,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  detail,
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
    );
  }
}

class _ProviderMark extends StatelessWidget {
  const _ProviderMark({required this.mark});

  final String mark;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        mark,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: colors.onPrimaryContainer,
          fontWeight: FontWeight.w900,
          letterSpacing: -.2,
        ),
      ),
    );
  }
}
