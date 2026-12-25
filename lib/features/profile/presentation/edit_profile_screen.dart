import 'package:flutter/material.dart';

import '../../../app/layout/app_adaptive_modal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../shared/widgets/centered_form_page.dart';
import '../../auth/domain/auth_validators.dart';
import '../../developers/presentation/developer_verification_sheet.dart';
import '../../social/application/social_providers.dart';
import '../application/profile_providers.dart';
import '../domain/developer_profile.dart';

class EditProfileScreen extends ConsumerWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentDeveloperProfileProvider);
    return profile.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) =>
          const Center(child: Text('Your profile could not be loaded.')),
      data: (value) => value == null
          ? const Center(child: Text('No developer profile was found.'))
          : _EditProfileForm(profile: value),
    );
  }
}

class _EditProfileForm extends ConsumerStatefulWidget {
  const _EditProfileForm({required this.profile});

  final DeveloperProfile profile;

  @override
  ConsumerState<_EditProfileForm> createState() => _EditProfileFormState();
}

class _EditProfileFormState extends ConsumerState<_EditProfileForm> {
  final _formKey = GlobalKey<FormState>();
  late final _displayNameController = TextEditingController(
    text: widget.profile.displayName,
  );
  late final _usernameController = TextEditingController(
    text: widget.profile.username,
  );
  late final _bioController = TextEditingController(text: widget.profile.bio);
  late final _githubController = TextEditingController(
    text: widget.profile.githubUrl ?? '',
  );
  late final _websiteController = TextEditingController(
    text: widget.profile.websiteUrl ?? '',
  );
  late final _stackController = TextEditingController(
    text: widget.profile.techStack.join(', '),
  );
  late final _rolesController = TextEditingController(
    text: widget.profile.collaborationRoles.join(', '),
  );
  late String _availabilityStatus = widget.profile.availabilityStatus;
  late bool _isPrivate = widget.profile.isPrivate;
  bool _isSaving = false;

  @override
  void dispose() {
    _displayNameController.dispose();
    _usernameController.dispose();
    _bioController.dispose();
    _githubController.dispose();
    _websiteController.dispose();
    _stackController.dispose();
    _rolesController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final repository = ref.read(profileRepositoryProvider);
    if (repository == null) return;

    setState(() => _isSaving = true);
    try {
      final username = normalizeUsername(_usernameController.text);
      final available = await repository.isUsernameAvailable(username);
      if (!available) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('That username is already taken.')),
          );
        }
        return;
      }

      final techStack = _stackController.text
          .split(',')
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .toSet()
          .take(12)
          .toList(growable: false);

      final collaborationRoles = _rolesController.text
          .split(',')
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .toSet()
          .take(12)
          .toList(growable: false);

      await repository.updateCurrentProfile(
        username: username,
        displayName: _displayNameController.text.trim(),
        bio: _bioController.text.trim(),
        githubUrl: _githubController.text.trim().isEmpty
            ? null
            : _githubController.text.trim(),
        websiteUrl: _websiteController.text.trim().isEmpty
            ? null
            : _websiteController.text.trim(),
        techStack: techStack,
        collaborationRoles: collaborationRoles,
        availabilityStatus: _availabilityStatus,
        isPrivate: _isPrivate,
      );

      ref.invalidate(currentDeveloperProfileProvider);
      ref.invalidate(homeLandingProvider);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Profile updated.')));
        context.go(AppRoutes.profile);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not save your profile. Check your details and try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(profileRepositoryProvider);
    return CenteredFormPage(
      title: 'Edit profile',
      description: 'Update your developer details.',
      footer: TextButton(
        onPressed: () => context.go(AppRoutes.profile),
        child: const Text('Cancel'),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _displayNameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Display name'),
              validator: validateDisplayName,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _usernameController,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Username',
                prefixText: '@ ',
              ),
              validator: validateUsername,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _bioController,
              minLines: 2,
              maxLines: 4,
              maxLength: 280,
              decoration: const InputDecoration(
                labelText: 'Bio',
                hintText: 'What are you building or learning?',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _stackController,
              decoration: const InputDecoration(
                labelText: 'Tech stack',
                hintText: 'Flutter, Dart, Supabase',
                helperText: 'Separate items with commas. Up to 12 items.',
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _rolesController,
              decoration: const InputDecoration(
                labelText: 'Collaboration roles',
                hintText: 'Frontend, Mobile, Backend',
                helperText: 'Roles you can contribute. Separate items with commas.',
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _availabilityStatus,
              decoration: const InputDecoration(labelText: 'Collaboration availability'),
              items: const [
                DropdownMenuItem(value: 'open', child: Text('Open to work with teams')),
                DropdownMenuItem(value: 'selective', child: Text('Selective opportunities')),
                DropdownMenuItem(value: 'unavailable', child: Text('Not available right now')),
              ],
              onChanged: _isSaving
                  ? null
                  : (value) => setState(() => _availabilityStatus = value ?? 'open'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _githubController,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'GitHub profile URL',
                prefixIcon: Icon(Icons.code_rounded),
                hintText: 'https://github.com/username',
              ),
              validator: validateOptionalHttpsUrl,
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => context.push(AppRoutes.githubIntegration),
              icon: const Icon(Icons.link_rounded, size: 18),
              label: const Text('Connect GitHub & import repositories'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _websiteController,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Website URL',
                prefixIcon: Icon(Icons.language_rounded),
                hintText: 'https://example.com',
              ),
              validator: validateOptionalHttpsUrl,
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: widget.profile.isVerified
                  ? null
                  : () => AppAdaptiveModal.show<void>(
                        context: context,
                        isScrollControlled: true,
                        showDragHandle: true,
                        builder: (_) => const DeveloperVerificationRequestSheet(),
                      ),
              icon: Icon(
                widget.profile.isVerified
                    ? Icons.verified_rounded
                    : Icons.verified_user_outlined,
              ),
              label: Text(
                widget.profile.isVerified
                    ? 'Verified developer'
                    : 'Request developer verification',
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile.adaptive(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              value: _isPrivate,
              onChanged: _isSaving
                  ? null
                  : (value) => setState(() => _isPrivate = value),
              title: const Text('Private account'),
              subtitle: const Text(
                'Followers only can see your posts and stories.',
              ),
            ),
            const SizedBox(height: 12),
            FormSubmitButton(
              label: 'Save profile',
              isLoading: _isSaving,
              onPressed: repository == null || _isSaving ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
