import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/app/app.dart';
import 'package:hellodev/app/shell/app_shell.dart';
import 'package:hellodev/app/router/app_router.dart';
import 'package:hellodev/app/router/app_routes.dart';
import 'package:hellodev/app/theme/app_theme.dart';
import 'package:hellodev/core/providers/supabase_client_provider.dart';
import 'package:hellodev/features/auth/presentation/auth_screens.dart';

Widget _app() {
  return ProviderScope(
    overrides: [supabaseClientProvider.overrideWithValue(null)],
    child: const HelloDevApp(),
  );
}

// These screens start with async providers that resolve to empty states when
// Supabase is not configured. Pump a bounded number of frames rather than
// pumpAndSettle: indeterminate progress indicators can otherwise keep widget
// tests pumping until the global settle timeout expires.
Future<void> _pumpReady(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

Future<void> _openDestination(WidgetTester tester, String destination) async {
  final target = find.byKey(ValueKey('navigation-$destination'));
  expect(target, findsOneWidget);
  await tester.ensureVisible(target);
  await tester.tap(target);
  await _pumpReady(tester);
}

void main() {
  test('desktop workspace layout is reserved for wide web viewports', () {
    expect(
      AppShell.shouldUseDesktopWebLayout(width: 1160, isWeb: true),
      isTrue,
    );
    expect(
      AppShell.shouldUseDesktopWebLayout(width: 1159, isWeb: true),
      isFalse,
    );
    expect(
      AppShell.shouldUseDesktopWebLayout(width: 1440, isWeb: false),
      isFalse,
    );
  });

  testWidgets('boots on Home with builder navigation', (tester) async {
    await tester.pumpWidget(_app());
    await _pumpReady(tester);

    expect(find.text('HelloDev'), findsOneWidget);
    expect(find.byTooltip('Activity'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('non-home-screen-top-inset')),
      findsNothing,
    );
    expect(find.text('Your profile'), findsOneWidget);
    expect(find.byKey(const ValueKey('navigation-you')), findsOneWidget);
    expect(find.text('For you'), findsOneWidget);
    expect(find.text('Following'), findsOneWidget);
    expect(find.text('Latest'), findsNothing);
    expect(find.byTooltip('Sort feed'), findsOneWidget);
    expect(find.byTooltip('Watch clips'), findsOneWidget);
    expect(find.byKey(const ValueKey('navigation-discover')), findsOneWidget);
    expect(find.byKey(const ValueKey('navigation-build')), findsOneWidget);
    expect(find.byKey(const ValueKey('navigation-connect')), findsOneWidget);
    expect(find.byKey(const ValueKey('navigation-workshop')), findsOneWidget);
    expect(find.byKey(const ValueKey('navigation-you')), findsOneWidget);
    expect(find.byKey(const ValueKey('navigation-search')), findsNothing);
    expect(find.byKey(const ValueKey('navigation-reels')), findsNothing);
    expect(find.byKey(const ValueKey('navigation-inbox')), findsNothing);
    expect(find.byKey(const ValueKey('navigation-profile')), findsNothing);
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).destinations, hasLength(5));
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('Build keeps its focused workspace tabs', (tester) async {
    await tester.pumpWidget(_app());
    await _pumpReady(tester);

    await _openDestination(tester, 'build');

    expect(find.text('HelloDev'), findsNothing);
    expect(find.byTooltip('Activity'), findsNothing);
    expect(
      find.byKey(const ValueKey('non-home-screen-top-inset')),
      findsOneWidget,
    );

    final tabs = find.byType(TabBar).first;
    for (final label in ['Worlds', 'Help', 'Missions', 'Impact']) {
      expect(
        find.descendant(of: tabs, matching: find.text(label)),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(of: tabs, matching: find.text('Developers')),
      findsNothing,
    );
    expect(find.text('Community'), findsNothing);
    expect(find.text('Grow together.'), findsNothing);
    expect(find.byType(TabBar), findsOneWidget);

    await tester.tap(find.text('Missions'));
    await _pumpReady(tester);
    expect(find.text('No active missions right now.'), findsOneWidget);

    await tester.tap(find.text('Impact'));
    await _pumpReady(tester);
    expect(find.text('Your contribution journey starts here.'), findsOneWidget);
    expect(find.text('points'), findsOneWidget);
  });

  testWidgets('opens the unified Connect area from the center tab', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await _pumpReady(tester);

    await _openDestination(tester, 'connect');

    expect(find.text('Connect'), findsNWidgets(2));
    final connectTabs = find.byType(TabBar).first;
    expect(
      find.descendant(of: connectTabs, matching: find.text('People')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: connectTabs, matching: find.text('Messages')),
      findsOneWidget,
    );
    expect(find.text('Find the right people to build with.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('non-home-screen-top-inset')),
      findsOneWidget,
    );
    expect(find.text('HelloDev'), findsNothing);
    expect(find.byTooltip('Activity'), findsNothing);
    expect(find.text('Search by name, bio, language, framework, role and availability.'), findsOneWidget);
    expect(find.byKey(const ValueKey('navigation-connect')), findsOneWidget);
  });

  testWidgets('opens the dedicated Workshop destination', (tester) async {
    await tester.pumpWidget(_app());
    await _pumpReady(tester);

    await _openDestination(tester, 'workshop');

    expect(find.text('WORKSHOP'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('non-home-screen-top-inset')),
      findsOneWidget,
    );
    expect(find.text('HelloDev'), findsNothing);
    expect(find.byTooltip('Activity'), findsNothing);
    expect(find.text('Build together, live.'), findsOneWidget);
    expect(find.text('No one is live right now.'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('Profile keeps a balanced top inset without the shared header', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await _pumpReady(tester);

    await _openDestination(tester, 'you');

    expect(
      find.byKey(const ValueKey('non-home-screen-top-inset')),
      findsOneWidget,
    );
    expect(find.text('HelloDev'), findsNothing);
    expect(find.byTooltip('Activity'), findsNothing);
  });

  testWidgets('opens full-screen clips from Discover', (tester) async {
    await tester.pumpWidget(_app());
    await _pumpReady(tester);

    await tester.tap(find.byTooltip('Watch clips'));
    await _pumpReady(tester);

    expect(
      find.text('Your next build could be the first reel.'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('non-home-screen-top-inset')),
      findsNothing,
    );
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('Connect contains People and Messages; Activity stays in Discover', (tester) async {
    await tester.pumpWidget(_app());
    await _pumpReady(tester);

    await _openDestination(tester, 'connect');
    final connectTabs = find.byType(TabBar).first;
    await tester.tap(find.descendant(of: connectTabs, matching: find.text('Messages')));
    await _pumpReady(tester);
    expect(find.text('No conversations yet.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('non-home-screen-top-inset')),
      findsOneWidget,
    );
    expect(find.text('HelloDev'), findsNothing);
    expect(find.byTooltip('Activity'), findsNothing);

    await _openDestination(tester, 'discover');
    expect(find.text('HelloDev'), findsOneWidget);
    final activityButton = find.byTooltip('Activity');
    expect(activityButton, findsOneWidget);
    await tester.tap(activityButton);
    await _pumpReady(tester);

    expect(find.text('Activity'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('non-home-screen-top-inset')),
      findsOneWidget,
    );
    expect(find.byTooltip('Activity'), findsNothing);
    expect(find.text('You’re all caught up.'), findsOneWidget);
  });

  testWidgets('uses a navigation rail on wide screens', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_app());
    await _pumpReady(tester);

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('unknown routes provide a working path back to Home', (
    tester,
  ) async {
    final router = buildAppRouter(initialLocation: '/not-a-real-page');
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [supabaseClientProvider.overrideWithValue(null)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await _pumpReady(tester);

    expect(find.text('Page not found'), findsOneWidget);

    await tester.tap(find.text('Back to Feed'));
    await _pumpReady(tester);

    expect(find.text('Your profile'), findsOneWidget);
    expect(find.byKey(const ValueKey('navigation-you')), findsOneWidget);
    expect(find.text('For you'), findsOneWidget);
  });

  testWidgets('auth screen presents email sign-in and account creation', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [supabaseClientProvider.overrideWithValue(null)],
        child: const MaterialApp(home: SignInScreen()),
      ),
    );
    await _pumpReady(tester);

    expect(find.text('Welcome back.'), findsOneWidget);
    expect(find.text('Email address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue with GitHub'), findsOneWidget);
  });

  testWidgets('new account screen offers email, Google and GitHub signup', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [supabaseClientProvider.overrideWithValue(null)],
        child: const MaterialApp(home: SignUpScreen()),
      ),
    );
    await _pumpReady(tester);

    expect(find.text('Display name'), findsOneWidget);
    expect(find.text('Email address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue with GitHub'), findsOneWidget);
    expect(find.text('Username'), findsNothing);
  });

  test('light and dark themes use the bundled Lato family throughout', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      expect(theme.textTheme.bodyMedium?.fontFamily, AppTheme.fontFamily);

      final textStyles = [
        theme.textTheme.displayLarge,
        theme.textTheme.displayMedium,
        theme.textTheme.displaySmall,
        theme.textTheme.headlineLarge,
        theme.textTheme.headlineMedium,
        theme.textTheme.headlineSmall,
        theme.textTheme.titleLarge,
        theme.textTheme.titleMedium,
        theme.textTheme.titleSmall,
        theme.textTheme.bodyLarge,
        theme.textTheme.bodyMedium,
        theme.textTheme.bodySmall,
        theme.textTheme.labelLarge,
        theme.textTheme.labelMedium,
        theme.textTheme.labelSmall,
      ];

      expect(
        textStyles.every((style) => style?.fontFamily == AppTheme.fontFamily),
        isTrue,
      );
    }
  });

  test('all Lato font weights are bundled locally for offline use', () async {
    for (final asset in [
      'assets/fonts/Lato-Regular.ttf',
      'assets/fonts/Lato-Medium.ttf',
      'assets/fonts/Lato-Bold.ttf',
      'assets/fonts/Lato-Black.ttf',
    ]) {
      final fontData = await rootBundle.load(asset);
      expect(fontData.lengthInBytes, greaterThan(0), reason: asset);
    }
  });

  test('auth and social route constants remain stable', () {
    expect(AppRoutes.editProfile, '/profile/edit');
    expect(AppRoutes.githubIntegration, '/profile/github');
    expect(AppRoutes.search, '/search');
    expect(AppRoutes.platformConnectionsPath, '/profile/connections');
    expect(AppRoutes.auth, '/auth');
    expect(AppRoutes.signUp, '/auth/sign-up');
    expect(AppRoutes.authComplete, '/auth/complete');
    expect(AppRoutes.onboarding, '/onboarding');
    expect(AppRoutes.suggestedDevelopers, '/onboarding/developers');
    expect(AppRoutes.welcome, '/welcome');
    expect(AppRoutes.updatePassword, '/reset-password');
    expect(AppRoutes.storyViewerPath('story-id'), '/story/story-id');
    expect(AppRoutes.reels, '/reels');
    expect(AppRoutes.notifications, '/notifications');
    expect(AppRoutes.creatorStudioPath(), '/live/create/studio');
    expect(AppRoutes.creatorDraftPath('draft-id'), '/live/create/draft/draft-id');
    expect(
      AppRoutes.conversationPath('conversation-id'),
      '/inbox/conversation/conversation-id',
    );
  });
}
