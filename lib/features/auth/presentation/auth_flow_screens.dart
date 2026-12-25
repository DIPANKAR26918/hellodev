import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/layout/app_responsive.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/providers/supabase_client_provider.dart';
import '../../profile/application/profile_providers.dart';
import '../../profile/domain/developer_profile.dart';
import '../../social/application/social_providers.dart';
import '../../social/domain/social_models.dart';
import '../application/auth_providers.dart';
import '../domain/auth_validators.dart';

class AuthCompletionScreen extends ConsumerStatefulWidget {
  const AuthCompletionScreen({
    super.key,
    this.emailVerified = false,
    this.nextLocation,
  });

  final bool emailVerified;
  final String? nextLocation;

  @override
  ConsumerState<AuthCompletionScreen> createState() =>
      _AuthCompletionScreenState();
}

class _AuthCompletionScreenState extends ConsumerState<AuthCompletionScreen> {
  String? _error;
  bool _resolving = true;
  bool _emailVerificationDetected = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _continue());
  }

  Future<void> _continue() async {
    final client = ref.read(supabaseClientProvider);
    final user = client?.auth.currentUser;
    if (client == null || user == null) {
      if (mounted) context.go(AppRoutes.auth);
      return;
    }

    try {
      final routeState = ref.read(authRouteStateProvider);
      final complete = await routeState.isOnboardingCompleted(client, user.id);
      final provider = user.appMetadata['provider'] as String?;
      final isEmailVerification =
          widget.emailVerified || (!complete && provider == 'email');
      if (mounted) {
        setState(() => _emailVerificationDetected = isEmailVerification);
      }
      await Future<void>.delayed(
        Duration(milliseconds: isEmailVerification ? 1700 : 650),
      );
      if (!mounted) return;

      if (complete) {
        context.go(widget.nextLocation ?? AppRoutes.feed);
        return;
      }

      final repository = ref.read(profileRepositoryProvider);
      final dateOfBirth = await repository?.fetchCurrentDateOfBirth();
      if (!mounted) return;
      context.go(
        dateOfBirth == null
            ? AppRoutes.onboarding
            : AppRoutes.suggestedDevelopers,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _resolving = false;
        _error = 'We could not finish signing you in. Check your connection and retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      (widget.emailVerified || _emailVerificationDetected)
                          ? Icons.verified_rounded
                          : Icons.lock_open_rounded,
                      color: colors.onPrimaryContainer,
                      size: 38,
                    ),
                  ),
                  const SizedBox(height: 26),
                  Text(
                    (widget.emailVerified || _emailVerificationDetected)
                        ? 'Email verified.'
                        : 'You’re signed in.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    (widget.emailVerified || _emailVerificationDetected)
                        ? 'Your HelloDev account is ready. Opening the app now…'
                        : 'Getting your HelloDev account ready…',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (_resolving && _error == null)
                    const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    ),
                  if (_error != null) ...[
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.error),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        setState(() {
                          _resolving = true;
                          _error = null;
                        });
                        _continue();
                      },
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

class ProfileOnboardingScreen extends ConsumerStatefulWidget {
  const ProfileOnboardingScreen({super.key});

  @override
  ConsumerState<ProfileOnboardingScreen> createState() =>
      _ProfileOnboardingScreenState();
}

class _ProfileOnboardingScreenState
    extends ConsumerState<ProfileOnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  DateTime? _dateOfBirth;
  bool _loadingProfile = true;
  bool _saving = false;
  String? _loadError;
  String? _dateError;

  @override
  void initState() {
    super.initState();
    _loadExistingIdentity();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _loadExistingIdentity() async {
    try {
      final repository = ref.read(profileRepositoryProvider);
      if (repository == null) {
        throw StateError('Profile service is unavailable.');
      }

      final values = await Future.wait<Object?>([
        repository.fetchCurrentProfile(),
        repository.fetchCurrentDateOfBirth(),
      ]);
      if (!mounted) return;

      final profile = values[0] as DeveloperProfile?;
      final date = values[1] as DateTime?;
      if (profile != null) {
        _usernameController.text = profile.username;
      }
      setState(() {
        _dateOfBirth = date;
        _loadingProfile = false;
      });

      // A user who closed the app between saving their identity and opening
      // the suggestions step should resume there, not repeat the form.
      if (date != null && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) context.go(AppRoutes.suggestedDevelopers);
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingProfile = false;
        _loadError = 'Your account details could not be loaded.';
      });
    }
  }

  DateTime _lastAllowedBirthDate() {
    final today = DateUtils.dateOnly(DateTime.now());
    return DateTime(today.year - 13, today.month, today.day);
  }

  Future<void> _chooseBirthDate() async {
    final lastDate = _lastAllowedBirthDate();
    final initialDate = _dateOfBirth ?? DateTime(lastDate.year - 5, lastDate.month, lastDate.day);
    final value = await showDatePicker(
      context: context,
      initialDate: initialDate.isAfter(lastDate) ? lastDate : initialDate,
      firstDate: DateTime(1900),
      lastDate: lastDate,
      helpText: 'Select your date of birth',
      confirmText: 'Confirm date',
    );
    if (value == null || !mounted) {
      return;
    }
    setState(() {
      _dateOfBirth = DateUtils.dateOnly(value);
      _dateError = null;
    });
  }

  Future<void> _continue() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final date = _dateOfBirth;
    if (date == null) {
      setState(() => _dateError = 'Your date of birth is required.');
      return;
    }
    if (date.isAfter(_lastAllowedBirthDate())) {
      setState(() => _dateError = 'You must be at least 13 years old to join HelloDev.');
      return;
    }

    final repository = ref.read(profileRepositoryProvider);
    if (repository == null) return;

    setState(() => _saving = true);
    try {
      await repository.saveOnboardingIdentity(
        username: normalizeUsername(_usernameController.text),
        dateOfBirth: date,
      );
      ref.invalidate(currentDeveloperProfileProvider);
      if (!mounted) return;
      context.go(AppRoutes.suggestedDevelopers);
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().toLowerCase();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              message.contains('duplicate') || message.contains('username')
                  ? 'That developer ID is already taken. Choose another one.'
                  : message.contains('13 years')
                      ? 'You must be at least 13 years old to join HelloDev.'
                      : 'We could not save your details. Please try again.',
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _dateLabel(DateTime? value) {
    if (value == null) return 'Select your date of birth';
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${value.day} ${months[value.month - 1]} ${value.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return PopScope<Object?>(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: _loadingProfile
                  ? const Center(child: CircularProgressIndicator())
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(22, 34, 22, 28),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: colors.primaryContainer,
                                  borderRadius: BorderRadius.circular(15),
                                ),
                                child: Icon(
                                  Icons.badge_outlined,
                                  color: colors.onPrimaryContainer,
                                  size: 25,
                                ),
                              ),
                            ),
                            const SizedBox(height: 28),
                            Text(
                              'Set up your developer identity',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.65,
                                height: 1.12,
                              ),
                            ),
                            const SizedBox(height: 9),
                            Text(
                              'Choose the ID people will use to find and mention you, then add your date of birth.',
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: colors.onSurfaceVariant,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 30),
                            Text(
                              'Your HelloDev ID',
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 9),
                            TextFormField(
                              controller: _usernameController,
                              autocorrect: false,
                              textInputAction: TextInputAction.done,
                              decoration: const InputDecoration(
                                prefixText: '@ ',
                                hintText: 'your_id',
                                helperText: '3–20 characters · letters, numbers and underscores',
                              ),
                              validator: validateUsername,
                            ),
                            const SizedBox(height: 24),
                            Text(
                              'Date of birth',
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 9),
                            OutlinedButton(
                              onPressed: _chooseBirthDate,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(58),
                                alignment: Alignment.centerLeft,
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                side: BorderSide(
                                  color: _dateError == null
                                      ? colors.outlineVariant
                                      : colors.error,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.calendar_month_outlined,
                                    color: colors.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      _dateLabel(_dateOfBirth),
                                      style: theme.textTheme.bodyMedium?.copyWith(
                                        color: _dateOfBirth == null
                                            ? colors.onSurfaceVariant
                                            : colors.onSurface,
                                      ),
                                    ),
                                  ),
                                  const Icon(Icons.keyboard_arrow_down_rounded),
                                ],
                              ),
                            ),
                            if (_dateError != null) ...[
                              const SizedBox(height: 7),
                              Text(
                                _dateError!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.error,
                                ),
                              ),
                            ],
                            const SizedBox(height: 22),
                            Container(
                              padding: const EdgeInsets.all(15),
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(15),
                                border: Border.all(
                                  color: colors.outlineVariant.withValues(alpha: 0.65),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.shield_outlined,
                                    color: colors.primary,
                                    size: 21,
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Text(
                                      'Your birthday stays private and is never shown on your public profile. We use it to support account integrity and help keep HelloDev safe.',
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: colors.onSurfaceVariant,
                                        height: 1.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 26),
                            FilledButton(
                              onPressed: _saving || _loadError != null ? null : _continue,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(52),
                              ),
                              child: _saving
                                  ? const SizedBox(
                                      width: 19,
                                      height: 19,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Text('Continue'),
                            ),
                            if (_loadError != null) ...[
                              const SizedBox(height: 14),
                              Text(
                                _loadError!,
                                textAlign: TextAlign.center,
                                style: TextStyle(color: colors.error),
                              ),
                              TextButton(
                                onPressed: () {
                                  setState(() {
                                    _loadingProfile = true;
                                    _loadError = null;
                                  });
                                  _loadExistingIdentity();
                                },
                                child: const Text('Try again'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class SuggestedDevelopersScreen extends ConsumerStatefulWidget {
  const SuggestedDevelopersScreen({super.key});

  @override
  ConsumerState<SuggestedDevelopersScreen> createState() =>
      _SuggestedDevelopersScreenState();
}

class _SuggestedDevelopersScreenState
    extends ConsumerState<SuggestedDevelopersScreen> {
  final Map<String, String> _followStates = {};
  final Set<String> _busyIds = {};
  bool _finishing = false;

  Future<void> _toggleFollow(SocialCreator creator) async {
    final repository = ref.read(socialRepositoryProvider);
    if (repository == null || _busyIds.contains(creator.id)) return;
    setState(() => _busyIds.add(creator.id));
    try {
      final status = await repository.toggleFollow(creator.id);
      if (!mounted) return;
      setState(() => _followStates[creator.id] = status);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update this follow. Try again.')),
      );
    } finally {
      if (mounted) setState(() => _busyIds.remove(creator.id));
    }
  }

  Future<void> _finish() async {
    if (_finishing) return;
    final profileRepository = ref.read(profileRepositoryProvider);
    final client = ref.read(supabaseClientProvider);
    final userId = client?.auth.currentUser?.id;
    if (profileRepository == null || userId == null) return;

    setState(() => _finishing = true);
    try {
      await profileRepository.markOnboardingCompleted();
      ref.read(authRouteStateProvider).markOnboardingCompleted(userId);
      ref.invalidate(currentDeveloperProfileProvider);
      if (mounted) context.go(AppRoutes.welcome);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('We could not finish setting up your account. Please retry.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _finishing = false);
    }
  }


  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final suggestions = ref.watch(suggestedCreatorsProvider);

    return PopScope<Object?>(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: AppResponsive.isDesktopWeb(context) ? 1180 : 620,
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 24, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Find your people',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.6,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _finishing ? null : _finish,
                          child: const Text('Skip'),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Meet developers in the HelloDev community. Follow a few to make your feed feel like yours.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: suggestions.when(
                      loading: () => const Center(
                        child: CircularProgressIndicator(),
                      ),
                      error: (_, _) => Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('We could not load developer suggestions.'),
                              const SizedBox(height: 10),
                              TextButton(
                                onPressed: () => ref.invalidate(suggestedCreatorsProvider),
                                child: const Text('Try again'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      data: (creators) {
                        if (creators.isEmpty) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(28),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.groups_2_outlined,
                                    size: 42,
                                    color: colors.onSurfaceVariant,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'You’re early. More builders are joining soon.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyLarge,
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        return AppResponsive.isDesktopWeb(context)
                            ? GridView.builder(
                                padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                                gridDelegate:
                                    const SliverGridDelegateWithMaxCrossAxisExtent(
                                      maxCrossAxisExtent: 520,
                                      mainAxisExtent: 116,
                                      crossAxisSpacing: 13,
                                      mainAxisSpacing: 11,
                                    ),
                                itemCount: creators.length,
                                itemBuilder: (context, index) {
                                  final creator = creators[index];
                                  return DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: colors.surface,
                                      borderRadius: BorderRadius.circular(15),
                                      border: Border.all(
                                        color: colors.outlineVariant,
                                      ),
                                    ),
                                    child: _SuggestedDeveloperTile(
                                      creator: creator,
                                      followState: _followStates[creator.id] ??
                                          (creator.isFollowing ? 'accepted' : 'none'),
                                      busy: _busyIds.contains(creator.id),
                                      onFollow: () => _toggleFollow(creator),
                                    ),
                                  );
                                },
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                                itemCount: creators.length,
                                separatorBuilder: (_, _) => Divider(
                                  height: 1,
                                  color: colors.outlineVariant.withValues(alpha: 0.7),
                                ),
                                itemBuilder: (context, index) {
                                  final creator = creators[index];
                                  return _SuggestedDeveloperTile(
                                    creator: creator,
                                    followState: _followStates[creator.id] ??
                                        (creator.isFollowing ? 'accepted' : 'none'),
                                    busy: _busyIds.contains(creator.id),
                                    onFollow: () => _toggleFollow(creator),
                                    compact: true,
                                  );
                                },
                              );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 10, 22, 20),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _finishing ? null : _finish,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        child: _finishing
                            ? const SizedBox(
                                width: 19,
                                height: 19,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Continue to HelloDev'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SuggestedDeveloperTile extends StatelessWidget {
  const _SuggestedDeveloperTile({
    required this.creator,
    required this.followState,
    required this.busy,
    required this.onFollow,
    this.compact = false,
  });

  final SocialCreator creator;
  final String followState;
  final bool busy;
  final VoidCallback onFollow;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 2 : 12,
        vertical: compact ? 8 : 10,
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 25,
            backgroundColor: colors.primaryContainer,
            foregroundImage: creator.avatarUrl == null
                ? null
                : NetworkImage(creator.avatarUrl!),
            child: Text(
              creator.displayName.trim().isEmpty
                  ? 'D'
                  : creator.displayName.trim()[0].toUpperCase(),
              style: TextStyle(
                color: colors.onPrimaryContainer,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  creator.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '@${creator.username}${creator.bio.isEmpty ? '' : ' · ${creator.bio}'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 106,
            child: OutlinedButton(
              onPressed: busy ? null : onFollow,
              child: busy
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      followState == 'accepted'
                          ? 'Following'
                          : followState == 'pending'
                          ? 'Requested'
                          : 'Follow',
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 5), _openFeed);
  }

  void _openFeed() {
    if (mounted) context.go(AppRoutes.feed);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentDeveloperProfileProvider).asData?.value;
    final name = profile?.displayName.trim();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(
                    'assets/icons/hellodev-mark.webp',
                    width: 76,
                    height: 76,
                    filterQuality: FilterQuality.high,
                  ),
                  const SizedBox(height: 36),
                  Text(
                    'YOU’RE IN',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.35,
                    ),
                  ),
                  const SizedBox(height: 13),
                  Text(
                    name == null || name.isEmpty
                        ? 'Welcome to HelloDev.'
                        : 'Welcome, $name.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.9,
                      height: 1.08,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Your place to share what you’re building, find developers who get it, and turn good ideas into real projects.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.55,
                    ),
                  ),
                  const SizedBox(height: 34),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _openFeed,
                      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                      label: const Text('Enter HelloDev'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Taking you to your Home shortly…',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
