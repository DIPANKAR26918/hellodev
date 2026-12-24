import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart' show Math;
import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/build/presentation/problem_statement_html.dart';

void main() {
  testWidgets('renders inline and display TeX as native math widgets', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProblemStatementHtml(
              data: r'''
                <p>Find <tex-inline>\max(a_i)</tex-inline>.</p>
                <tex-display>\sum_{i=1}^{n} i</tex-display>
                <p>Unicode: Ω ≥ 1 🚀</p>
              ''',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Math), findsNWidgets(2));
  });
}