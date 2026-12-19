import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/router/app_routes.dart';
import '../../../shared/widgets/centered_form_page.dart';
import '../application/auth_providers.dart';
import '../domain/auth_validators.dart';
import 'auth_feedback.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;

  String _authDestination(String path) {
    final from = GoRouterState.of(context).uri.queryParameters['from'];
    return Uri(
      path: path,
      queryParameters: from == null ? null : {'from': from},
    ).toString();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final repository = ref.read(authRepositoryProvider);
    if (repository == null) {
      showAuthMessage(context, 'Supabase is not configured.', isError: true);
      return;
    }

    setState(() => _isLoading = true);
    try {
      await repository.signIn(
        email: _emailController.text,
        password: _passwordController.text,
      );
    } catch (error) {
      if (mounted) {
        showAuthMessage(context, authErrorMessage(error), isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _continueWithProvider(OAuthProvider provider) async {
    final repository = ref.read(authRepositoryProvider);
    if (repository == null || _isLoading) return;
    setState(() => _isLoading = true);
    try {
      await repository.signInWithProvider(provider);
    } catch (error) {
      if (mounted) {
        showAuthMessage(context, authErrorMessage(error), isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(authRepositoryProvider);
    return CenteredFormPage(
      title: 'Welcome back.',
      description: 'Sign in to continue.',
      footer: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('New to HelloDev?'),
          TextButton(
            onPressed: () => context.go(_authDestination(AppRoutes.signUp)),
            child: const Text('Create account'),
          ),
        ],
      ),
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [
                  AutofillHints.username,
                  AutofillHints.email,
                ],
                decoration: const InputDecoration(
                  labelText: 'Email address',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                ),
                validator: validateEmail,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: validatePassword,
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => context.go(AppRoutes.forgotPassword),
                  child: const Text('Forgot password?'),
                ),
              ),
              const SizedBox(height: 8),
              FormSubmitButton(
                label: 'Sign in',
                isLoading: _isLoading,
                onPressed: repository == null || _isLoading ? null : _submit,
              ),
              const SizedBox(height: 20),
              const _AuthDivider(),
              const SizedBox(height: 16),
              _SocialAuthButtons(
                isLoading: _isLoading || repository == null,
                onGoogle: () => _continueWithProvider(OAuthProvider.google),
                onGitHub: () => _continueWithProvider(OAuthProvider.github),
              ),
              if (repository == null) ...[
                const SizedBox(height: 12),
                Text(
                  'Supabase configuration is required to sign in.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _displayNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _emailSent = false;

  String _signInDestination() {
    final from = GoRouterState.of(context).uri.queryParameters['from'];
    return Uri(
      path: AppRoutes.auth,
      queryParameters: from == null ? null : {'from': from},
    ).toString();
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final repository = ref.read(authRepositoryProvider);
    if (repository == null) {
      showAuthMessage(context, 'Supabase is not configured.', isError: true);
      return;
    }

    setState(() => _isLoading = true);
    try {
      final response = await repository.signUp(
        email: _emailController.text,
        password: _passwordController.text,
        displayName: _displayNameController.text,
      );
      if (!mounted) return;

      if (response.session == null) {
        final userId = response.user?.id;
        if (userId != null) {
          ref
              .read(authRouteStateProvider)
              .markEmailVerificationPending(userId);
        }
        setState(() => _emailSent = true);
      }
    } catch (error) {
      if (mounted) {
        showAuthMessage(context, authErrorMessage(error), isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _continueWithProvider(OAuthProvider provider) async {
    final repository = ref.read(authRepositoryProvider);
    if (repository == null || _isLoading) return;
    setState(() => _isLoading = true);
    try {
      await repository.signInWithProvider(provider);
    } catch (error) {
      if (mounted) {
        showAuthMessage(context, authErrorMessage(error), isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(authRepositoryProvider);
    return CenteredFormPage(
      title: _emailSent ? 'Check your inbox.' : 'Make your work visible.',
      description: _emailSent
          ? 'Your confirmation link is on its way.'
          : 'Create your HelloDev account.',
      footer: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('Already have an account?'),
          TextButton(
            onPressed: () => context.go(_signInDestination()),
            child: const Text('Sign in'),
          ),
        ],
      ),
      child: _emailSent
          ? _EmailConfirmationNotice(
              email: _emailController.text.trim(),
              onChangeEmail: () => setState(() => _emailSent = false),
            )
          : AutofillGroup(
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _displayNameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.name],
                      decoration: const InputDecoration(
                        labelText: 'Display name',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                      validator: validateDisplayName,
                    ),
                    const SizedBox(height: 15),
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'Email address',
                        prefixIcon: Icon(Icons.mail_outline_rounded),
                      ),
                      validator: validateEmail,
                    ),
                    const SizedBox(height: 15),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.newPassword],
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: validatePassword,
                    ),
                    const SizedBox(height: 22),
                    FormSubmitButton(
                      label: 'Create account with email',
                      isLoading: _isLoading,
                      onPressed:
                          repository == null || _isLoading ? null : _submit,
                    ),
                    const SizedBox(height: 20),
                    const _AuthDivider(),
                    const SizedBox(height: 16),
                    _SocialAuthButtons(
                      isLoading: _isLoading || repository == null,
                      onGoogle: () =>
                          _continueWithProvider(OAuthProvider.google),
                      onGitHub: () =>
                          _continueWithProvider(OAuthProvider.github),
                    ),
                    if (repository == null) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Supabase configuration is required to create an account.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}

class _AuthDivider extends StatelessWidget {
  const _AuthDivider();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(child: Divider(color: colors.outlineVariant)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'OR CONTINUE WITH',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
        ),
        Expanded(child: Divider(color: colors.outlineVariant)),
      ],
    );
  }
}

class _SocialAuthButtons extends StatelessWidget {
  const _SocialAuthButtons({
    required this.isLoading,
    required this.onGoogle,
    required this.onGitHub,
  });

  final bool isLoading;
  final VoidCallback onGoogle;
  final VoidCallback onGitHub;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: isLoading ? null : onGoogle,
          icon: const _GoogleBrandMark(),
          label: const Text('Continue with Google'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 18),
          ),
        ),
        const SizedBox(height: 11),
        OutlinedButton.icon(
          onPressed: isLoading ? null : onGitHub,
          icon: Image.asset(
            'assets/icons/github.webp',
            width: 21,
            height: 21,
            color: Theme.of(context).brightness == Brightness.dark
                ? Colors.white
                : const Color(0xFF24292F),
            colorBlendMode: BlendMode.srcIn,
            filterQuality: FilterQuality.medium,
          ),
          label: const Text('Continue with GitHub'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 18),
          ),
        ),
      ],
    );
  }
}



class _GoogleBrandMark extends StatelessWidget {
  const _GoogleBrandMark();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 21,
      height: 21,
      child: CustomPaint(painter: _GoogleBrandPainter()),
    );
  }
}

class _GoogleBrandPainter extends CustomPainter {
  const _GoogleBrandPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide * 0.36;
    final rect = Rect.fromCircle(center: center, radius: radius);
    const strokeWidth = 3.6;

    void arc(Color color, double start, double sweep) {
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round,
      );
    }

    arc(const Color(0xFFEA4335), -1.57, 1.48);
    arc(const Color(0xFFFBBC05), -0.04, 1.48);
    arc(const Color(0xFF34A853), 1.52, 1.45);
    arc(const Color(0xFF4285F4), 3.02, 1.68);
    canvas.drawLine(
      Offset(center.dx + radius * 0.05, center.dy),
      Offset(size.width - 1.0, center.dy),
      Paint()
        ..color = const Color(0xFF4285F4)
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt,
    );
  }

  @override
  bool shouldRepaint(covariant _GoogleBrandPainter oldDelegate) => false;
}

class _EmailConfirmationNotice extends StatelessWidget {
  const _EmailConfirmationNotice({
    required this.email,
    required this.onChangeEmail,
  });

  final String email;
  final VoidCallback onChangeEmail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        Icon(
          Icons.mark_email_read_outlined,
          size: 54,
          color: colors.primary,
        ),
        const SizedBox(height: 18),
        Text(
          'We sent a confirmation link to',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 5),
        Text(
          email,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 15),
        Text(
          'Open the email and tap Confirm email. Your browser will verify it and return you to HelloDev automatically. You will not need to sign in again.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 24),
        const Center(
          child: SizedBox(
            width: 21,
            height: 21,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Waiting for email confirmation…',
          textAlign: TextAlign.center,
          style: theme.textTheme.labelLarge?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 18),
        TextButton(
          onPressed: onChangeEmail,
          child: const Text('Use a different email'),
        ),
      ],
    );
  }
}

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  bool _isLoading = false;
  bool _sent = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final repository = ref.read(authRepositoryProvider);
    if (repository == null) {
      showAuthMessage(context, 'Supabase is not configured.', isError: true);
      return;
    }

    setState(() => _isLoading = true);
    try {
      await repository.sendPasswordReset(_emailController.text);
      if (mounted) setState(() => _sent = true);
    } catch (error) {
      if (mounted) {
        showAuthMessage(context, authErrorMessage(error), isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(authRepositoryProvider);
    return CenteredFormPage(
      title: 'Reset your password.',
      description: 'Enter your account email.',
      footer: TextButton.icon(
        onPressed: () => context.go(AppRoutes.auth),
        icon: const Icon(Icons.arrow_back_rounded),
        label: const Text('Back to sign in'),
      ),
      child: _sent
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.mark_email_read_outlined, size: 42),
                const SizedBox(height: 14),
                const Text(
                  'Check your inbox for a reset link. If an account exists for that address, an email will arrive shortly.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                OutlinedButton(
                  onPressed: () => context.go(AppRoutes.auth),
                  child: const Text('Return to sign in'),
                ),
              ],
            )
          : Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Email address',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                    ),
                    validator: validateEmail,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 22),
                  FormSubmitButton(
                    label: 'Send reset link',
                    isLoading: _isLoading,
                    onPressed: repository == null || _isLoading
                        ? null
                        : _submit,
                  ),
                ],
              ),
            ),
    );
  }
}

class UpdatePasswordScreen extends ConsumerStatefulWidget {
  const UpdatePasswordScreen({super.key});

  @override
  ConsumerState<UpdatePasswordScreen> createState() =>
      _UpdatePasswordScreenState();
}

class _UpdatePasswordScreenState extends ConsumerState<UpdatePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final repository = ref.read(authRepositoryProvider);
    if (repository == null) return;

    setState(() => _isLoading = true);
    try {
      await repository.updatePassword(_passwordController.text);
      if (mounted) {
        showAuthMessage(context, 'Password updated successfully.');
        context.go(AppRoutes.feed);
      }
    } catch (error) {
      if (mounted) {
        showAuthMessage(context, authErrorMessage(error), isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(authRepositoryProvider);
    return CenteredFormPage(
      title: 'Choose a new password.',
      description: 'Choose a new password with at least 8 characters.',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(
                labelText: 'New password',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: validatePassword,
            ),
            const SizedBox(height: 15),
            TextFormField(
              controller: _confirmPasswordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Confirm new password',
                prefixIcon: Icon(Icons.lock_reset_outlined),
              ),
              validator: (value) {
                if (value != _passwordController.text) {
                  return 'The passwords do not match.';
                }
                return null;
              },
            ),
            const SizedBox(height: 22),
            FormSubmitButton(
              label: 'Update password',
              isLoading: _isLoading,
              onPressed: repository == null || _isLoading ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}
