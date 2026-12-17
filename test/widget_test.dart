import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/app/app.dart';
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

void main() {
  testWidgets('boots on Home with social navigation', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('HelloDev'), findsOneWidget);
    expect(find.text('Your developer circle'), findsOneWidget);
    expect(find.text('Stories'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('Create'), findsOneWidget);
    expect(find.text('Reels'), findsOneWidget);
    expect(find.text('Inbox'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('navigates to Explore from bottom navigation', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();

    expect(find.text('Discover your next collaborator.'), findsOneWidget);
  });

  testWidgets('opens the full-screen Reels destination', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reels'));
    await tester.pumpAndSettle();

    expect(
      find.text('Your next build could be the first reel.'),
      findsOneWidget,
    );
    expect(find.byType(NavigationBar), findsNothing);
  });
  testWidgets('opens Inbox and Activity destinations', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Inbox'));
    await tester.pumpAndSettle();
    expect(find.text('Good work starts conversations.'), findsOneWidget);

    await tester.tap(find.byTooltip('Activity'));
    await tester.pumpAndSettle();
    expect(find.text('You are all caught up.'), findsOneWidget);
  });

  testWidgets('opens group-ready Inbox and Activity destinations', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Inbox'));
    await tester.pumpAndSettle();
    expect(find.text('Good work starts conversations.'), findsOneWidget);

    await tester.tap(find.byTooltip('Activity'));
    await tester.pumpAndSettle();
    expect(find.text('You are all caught up.'), findsOneWidget);
  });

  testWidgets('uses a navigation rail on wide screens', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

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
    await tester.pumpAndSettle();

    expect(find.text('Page not found'), findsOneWidget);

    await tester.tap(find.text('Back to Feed'));
    await tester.pumpAndSettle();

    expect(find.text('Your developer circle'), findsOneWidget);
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
    await tester.pumpAndSettle();

    expect(find.text('Welcome back.'), findsOneWidget);
    expect(find.text('Email address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
  });

  test('light and dark themes use the bundled Lato family', () {
    expect(AppTheme.light.textTheme.bodyMedium?.fontFamily, 'Lato');
    expect(AppTheme.dark.textTheme.bodyMedium?.fontFamily, 'Lato');
  });

  test('auth and social route constants remain stable', () {
    expect(AppRoutes.editProfile, '/profile/edit');
    expect(AppRoutes.auth, '/auth');
    expect(AppRoutes.signUp, '/auth/sign-up');
    expect(AppRoutes.updatePassword, '/reset-password');
    expect(AppRoutes.storyViewerPath('story-id'), '/story/story-id');
    expect(AppRoutes.reels, '/reels');
    expect(AppRoutes.notifications, '/notifications');
    expect(
      AppRoutes.conversationPath('conversation-id'),
      '/inbox/conversation/conversation-id',
    );
    expect(AppRoutes.notifications, '/notifications');
    expect(
      AppRoutes.conversationPath('conversation-id'),
      '/inbox/conversation/conversation-id',
    );
  });
}
