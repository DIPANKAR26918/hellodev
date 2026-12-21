import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/core/providers/supabase_client_provider.dart';
import 'package:hellodev/features/social/application/social_providers.dart';
import 'package:hellodev/features/social/presentation/reels_screen.dart';

Future<void> _pumpReady(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
}

void main() {
  testWidgets('Reels feed retry reruns the failed request', (tester) async {
    var attempts = 0;

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          supabaseClientProvider.overrideWithValue(null),
          reelsFeedProvider.overrideWith((ref) async {
            attempts++;
            if (attempts == 1) {
              throw Exception('temporary network failure');
            }
            return const [];
          }),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ReelsScreen()),
        ),
      ),
    );
    await _pumpReady(tester);

    expect(find.text('Reels could not load.'), findsOneWidget);
    expect(find.text('Refresh'), findsOneWidget);
    expect(attempts, 1);

    await tester.tap(find.text('Refresh'));
    await _pumpReady(tester);

    expect(attempts, 2);
    expect(find.text('Reels could not load.'), findsNothing);
    expect(find.text('Your next build could be the first reel.'), findsOneWidget);
  });

  testWidgets('Reels empty state offers a path to create a Reel', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supabaseClientProvider.overrideWithValue(null),
          reelsFeedProvider.overrideWith((ref) async => const []),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ReelsScreen()),
        ),
      ),
    );
    await _pumpReady(tester);

    expect(find.text('Your next build could be the first reel.'), findsOneWidget);
    expect(find.text('Create a video'), findsOneWidget);
  });
}
