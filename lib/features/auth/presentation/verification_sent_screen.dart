import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/router/app_routes.dart';
import '../application/auth_providers.dart';
import 'auth_scaffold.dart';

class VerificationSentScreen extends ConsumerStatefulWidget {
  const VerificationSentScreen({required this.email, super.key});

  final String email;

  @override
  ConsumerState<VerificationSentScreen> createState() =>
      _VerificationSentScreenState();
}

class _VerificationSentScreenState
    extends ConsumerState<VerificationSentScreen> {
  bool _isResending = false;
  bool _resent = false;
  String? _errorMessage;

  Future<void> _resend() async {
    if (widget.email.isEmpty) {
      return;
    }

    setState(() {
      _isResending = true;
      _errorMessage = null;
      _resent = false;
    });

    try {
      await ref
          .read(authServiceProvider)
          .resendSignUpVerification(widget.email);
      if (mounted) {
        setState(() => _resent = true);
      }
    } on AuthException catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'We could not resend the email. Please try later.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isResending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Verify your email.',
      description:
          'Open the confirmation link we sent. Once your email is verified, sign in to finish your developer profile.',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.mark_email_unread_outlined,
                  size: 40,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
                const SizedBox(height: 14),
                Text(
                  widget.email,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (_resent) ...[
            const SizedBox(height: 14),
            const Text('A new confirmation email has been sent.'),
          ],
          if (_errorMessage != null) ...[
            const SizedBox(height: 14),
            Text(
              _errorMessage!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _isResending ? null : _resend,
            child: _isResending
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Resend confirmation email'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => context.go(AppRoutes.authSignIn),
            child: const Text('I have verified my email'),
          ),
        ],
      ),
      footer: TextButton(
        onPressed: () => context.go(AppRoutes.authSignUp),
        child: const Text('Use a different email address'),
      ),
    );
  }
}
