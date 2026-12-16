import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/providers/supabase_client_provider.dart';
import '../../profile/application/profile_providers.dart';

class AuthGateScreen extends ConsumerStatefulWidget {
  const AuthGateScreen({super.key});

  @override
  ConsumerState<AuthGateScreen> createState() => _AuthGateScreenState();
}

class _AuthGateScreenState extends ConsumerState<AuthGateScreen> {
  String? _errorMessage;
  bool _isResolving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _resolveDestination());
  }

  Future<void> _resolveDestination() async {
    if (_isResolving) {
      return;
    }

    _isResolving = true;
    final client = ref.read(supabaseClientProvider);
    final user = client?.auth.currentUser;

    if (user == null) {
      _isResolving = false;
      if (mounted) {
        context.go(AppRoutes.authSignIn);
      }
      return;
    }

    if (mounted) {
      setState(() => _errorMessage = null);
    }

    try {
      final profile = await ref
          .read(profileRepositoryProvider)
          .getByUserId(user.id);

      if (!mounted) {
        return;
      }

      context.go(
        profile?.onboardingCompleted == true
            ? AppRoutes.feed
            : AppRoutes.onboarding,
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'We could not load your developer profile. Check your connection and try again.',
        );
      }
    } finally {
      _isResolving = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_errorMessage == null) ...[
                    const CircularProgressIndicator(),
                    const SizedBox(height: 20),
                    Text(
                      'Getting your workspace ready…',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ] else ...[
                    Icon(
                      Icons.cloud_off_outlined,
                      size: 42,
                      color: colors.error,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _resolveDestination,
                      child: const Text('Try again'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
