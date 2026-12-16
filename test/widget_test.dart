import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/app/app.dart';

void main() {
  testWidgets('boots on Feed with the primary navigation', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: HelloDevApp()));
    await tester.pumpAndSettle();

    expect(find.text('HelloDev'), findsOneWidget);
    expect(find.text('Build in public.'), findsOneWidget);
    expect(find.text('Feed'), findsOneWidget);
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('Create'), findsOneWidget);
    expect(find.text('Inbox'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
  });

  testWidgets('navigates to Explore from the bottom navigation', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: HelloDevApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();

    expect(find.text('Find your next collaborator.'), findsOneWidget);
  });
}
