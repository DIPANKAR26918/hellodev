import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/app/app.dart';
import 'package:hellodev/app/router/app_router.dart';
import 'package:hellodev/app/router/app_routes.dart';
import 'package:hellodev/core/providers/supabase_client_provider.dart';

void main() {
  ProviderScope appUnderTest() {
    return ProviderScope(
      overrides: [supabaseClientProvider.overrideWithValue(null)],
      child: const HelloDevApp(),
    );
  }

  testWidgets('boots on Feed with the primary navigation', (tester) async {
    await tester.pumpWidget(appUnderTest());
    await tester.pumpAndSettle();

    expect(find.text('HelloDev'), findsOneWidget);
    expect(find.text('Build in public.'), findsOneWidget);
    expect(find.text('Feed'), findsOneWidget);
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('Create'), findsOneWidget);
    expect(find.text('Inbox'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('navigates to Explore from the bottom navigation', (
    tester,
  ) async {
    await tester.pumpWidget(appUnderTest());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();

    expect(find.text('Find your next collaborator.'), findsOneWidget);
  });

  testWidgets('uses a navigation rail on wide screens', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(appUnderTest());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('renders the sign-up screen from its route', (tester) async {
    final router = buildAppRouter(initialLocation: AppRoutes.authSignUp);
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    expect(find.text('Build with people who get it.'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Display name'), findsOneWidget);
  });

  testWidgets('unknown routes provide a working path back to Feed', (
    tester,
  ) async {
    final router = buildAppRouter(initialLocation: '/not-a-real-page');
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    expect(find.text('Page not found'), findsOneWidget);

    await tester.tap(find.text('Back to Feed'));
    await tester.pumpAndSettle();

    expect(find.text('Build in public.'), findsOneWidget);
  });
}
