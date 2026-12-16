import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/providers/supabase_client_provider.dart';
import '../application/profile_providers.dart';
import '../domain/developer_profile.dart';
import '../domain/profile_validation.dart';

class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _bioController = TextEditingController();
  final _techStackController = TextEditingController();
  final _githubController = TextEditingController();
  final _websiteController = TextEditingController();

  DeveloperProfile? _existingProfile;
  bool _isLoadingProfile = true;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _displayNameController.dispose();
    _bioController.dispose();
    _techStackController.dispose();
    _githubController.dispose();
    _websiteController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    final client = ref.read(supabaseClientProvider);
    final user = client?.auth.currentUser;
    if (user == null) {
      if (mounted) {
        context.go(AppRoutes.authSignIn);
      }
      return;
    }

    try {
      final profile = await ref
          .read(profileRepositoryProvider)
          .getByUserId(user.id);

      if (!mounted) {
        return;
      }

      _existingProfile = profile;
      final suggestedName = user.userMetadata?['display_name']?.toString() ??
          user.email?.split('@').first ??
          '';

      _displayNameController.text =
          profile?.displayName ?? suggestedName;

      final storedUsername = profile?.username ?? '';
      final isGeneratedUsername =
          RegExp(r'^dev_[a-f0-9]{12}$').hasMatch(storedUsername);
      _usernameController.text =
          isGeneratedUsername ? '' : storedUsername;

      _bioController.text = profile?.bio ?? '';
      _techStackController.text = profile?.techStack.join(', ') ?? '';
      _githubController.text = profile?.githubUrl ?? '';
      _websiteController.text = profile?.websiteUrl ?? '';
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'We could not load your profile. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingProfile = false);
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final client = ref.read(supabaseClientProvider);
    final user = client?.auth.currentUser;
    if (user == null) {
      if (mounted) {
        context.go(AppRoutes.authSignIn);
      }
      return;
    }

    final username = ProfileValidation.normalizeUsername(
      _usernameController.text,
    );

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final available = await ref
          .read(profileRepositoryProvider)
          .isUsernameAvailable(username: username, currentUserId: user.id);

      if (!available) {
        if (mounted) {
          setState(() => _errorMessage = 'That username is already taken.');
        }
        return;
      }

      await ref.read(profileRepositoryProvider).saveProfile(
            userId: user.id,
            username: username,
            displayName: _displayNameController.text.trim(),
            bio: _bioController.text.trim(),
            techStack: ProfileValidation.parseTechStack(
              _techStackController.text,
            ),
            avatarUrl: _existingProfile?.avatarUrl,
            githubUrl: ProfileValidation.normalizeOptionalUrl(
              _githubController.text,
            ),
            websiteUrl: ProfileValidation.normalizeOptionalUrl(
              _websiteController.text,
            ),
          );

      if (mounted) {
        context.go(AppRoutes.feed);
      }
    } on PostgrestException catch (error) {
      if (mounted) {
        final isDuplicate = error.code == '23505';
        setState(
          () => _errorMessage = isDuplicate
              ? 'That username is already taken. Try another one.'
              : 'We could not save your profile. Please try again.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage = 'We could not save your profile. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isEditing = _existingProfile?.onboardingCompleted == true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Developer profile'),
        leading: isEditing
            ? IconButton(
                tooltip: 'Back to Feed',
                onPressed: () => context.go(AppRoutes.feed),
                icon: const Icon(Icons.arrow_back_rounded),
              )
            : null,
      ),
      body: SafeArea(
        child: _isLoadingProfile
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null && _existingProfile == null
                ? _LoadError(
                    message: _errorMessage!,
                    onRetry: () {
                      setState(() {
                        _isLoadingProfile = true;
                        _errorMessage = null;
                      });
                      _loadProfile();
                    },
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                isEditing
                                    ? 'Keep your identity up to date.'
                                    : 'Make your work recognisable.',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.7,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Your profile is how other builders discover what you work with and what you are building.',
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  height: 1.5,
                                ),
                              ),
                              const SizedBox(height: 28),
                              _ProfileField(
                                controller: _usernameController,
                                label: 'Username',
                                hint: 'your_handle',
                                prefixText: '@',
                                textInputAction: TextInputAction.next,
                                validator: (value) =>
                                    ProfileValidation.usernameError(value ?? ''),
                              ),
                              const SizedBox(height: 16),
                              _ProfileField(
                                controller: _displayNameController,
                                label: 'Display name',
                                hint: 'How people should call you',
                                textCapitalization: TextCapitalization.words,
                                textInputAction: TextInputAction.next,
                                validator: (value) =>
                                    ProfileValidation.displayNameError(value ?? ''),
                              ),
                              const SizedBox(height: 16),
                              _ProfileField(
                                controller: _bioController,
                                label: 'Short bio',
                                hint: 'What are you interested in building?',
                                maxLines: 3,
                                maxLength: 280,
                                validator: (value) =>
                                    ProfileValidation.bioError(value ?? ''),
                              ),
                              const SizedBox(height: 16),
                              _ProfileField(
                                controller: _techStackController,
                                label: 'Tech stack',
                                hint: 'Flutter, Dart, Supabase',
                                helperText: 'Separate technologies with commas.',
                                textInputAction: TextInputAction.next,
                              ),
                              const SizedBox(height: 16),
                              _ProfileField(
                                controller: _githubController,
                                label: 'GitHub profile',
                                hint: 'github.com/yourname',
                                keyboardType: TextInputType.url,
                                textInputAction: TextInputAction.next,
                                validator: (value) =>
                                    ProfileValidation.urlError(value ?? ''),
                              ),
                              const SizedBox(height: 16),
                              _ProfileField(
                                controller: _websiteController,
                                label: 'Personal website',
                                hint: 'yourdomain.dev',
                                keyboardType: TextInputType.url,
                                textInputAction: TextInputAction.done,
                                validator: (value) =>
                                    ProfileValidation.urlError(value ?? ''),
                              ),
                              if (_errorMessage != null) ...[
                                const SizedBox(height: 16),
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: colors.errorContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    _errorMessage!,
                                    style: TextStyle(
                                      color: colors.onErrorContainer,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 24),
                              FilledButton(
                                onPressed: _isSaving ? null : _save,
                                child: _isSaving
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(
                                        isEditing
                                            ? 'Save changes'
                                            : 'Finish profile',
                                      ),
                              ),
                              if (!isEditing) ...[
                                const SizedBox(height: 12),
                                Text(
                                  'You can edit these details later from your profile.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
      ),
    );
  }
}

class _ProfileField extends StatelessWidget {
  const _ProfileField({
    required this.controller,
    required this.label,
    required this.hint,
    this.prefixText,
    this.helperText,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.keyboardType,
    this.maxLines = 1,
    this.maxLength,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final String? prefixText;
  final String? helperText;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final TextInputType? keyboardType;
  final int maxLines;
  final int? maxLength;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      keyboardType: keyboardType,
      maxLines: maxLines,
      maxLength: maxLength,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixText: prefixText,
        helperText: helperText,
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
