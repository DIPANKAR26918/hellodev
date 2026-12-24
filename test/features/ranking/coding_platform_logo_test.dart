import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/ranking/presentation/coding_platform_logo.dart';

void main() {
  const supportedPlatforms = [
    'leetcode',
    'codeforces',
    'codechef',
    'geeksforgeeks',
    'stackoverflow',
    'hackerrank',
  ];

  for (final platform in supportedPlatforms) {
    testWidgets('$platform renders its bundled brand logo', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: CodingPlatformLogo(platform: platform),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SvgPicture), findsOneWidget);
    });
  }

  testWidgets('unknown providers do not get an initial-letter fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: CodingPlatformLogo(platform: 'unknown-provider'),
          ),
        ),
      ),
    );

    expect(find.byType(SvgPicture), findsNothing);
    expect(find.byType(Text), findsNothing);
  });
}
