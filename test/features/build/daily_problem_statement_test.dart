import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/build/domain/daily_coding_problem.dart';

void main() {
  test('parses a native Codeforces statement and samples', () {
    final statement = DailyProblemStatement.fromMap({
      'name': 'In Search of Convenience',
      'timeLimit': '1 second',
      'memoryLimit': '256 megabytes',
      'statement': 'You are given an array. Find the required value.',
      'input': 'The first line contains an integer n.',
      'output': 'Print the answer.',
      'samples': [
        {'input': '3\n1 2 3', 'output': '6'},
        {'input': '2\n4 5', 'output': '9'},
      ],
      'note': 'The examples illustrate the operation.',
    });

    expect(statement.name, 'In Search of Convenience');
    expect(statement.timeLimit, '1 second');
    expect(statement.memoryLimit, '256 megabytes');
    expect(statement.statement, contains('array'));
    expect(statement.input, contains('integer'));
    expect(statement.output, 'Print the answer.');
    expect(statement.samples, hasLength(2));
    expect(statement.samples.first.input, '3\n1 2 3');
    expect(statement.samples.first.output, '6');
    expect(statement.note, contains('examples'));
  });

  test('preserves rich statement HTML with math and Unicode characters', () {
    final statement = DailyProblemStatement.fromMap({
      'statement': 'Find the maximum value.',
      'statementHtml': r'<p>Find <tex-inline>\max(a_i)</tex-inline> 🚀 and Ω.</p>',
      'inputHtml': '<p>First line: n ≥ 1.</p>',
      'outputHtml': '<p>Print the answer.</p>',
      'noteHtml': '<p>Use 10⁹ as the upper bound.</p>',
    });

    expect(statement.statementHtml, contains('<tex-inline>'));
    expect(statement.statementHtml, contains('🚀'));
    expect(statement.statementHtml, contains('Ω'));
    expect(statement.inputHtml, contains('≥'));
    expect(statement.noteHtml, contains('10⁹'));
  });

  test('handles a response without optional samples or note', () {
    final statement = DailyProblemStatement.fromMap({
      'statement': 'Solve the task.',
    });

    expect(statement.statement, 'Solve the task.');
    expect(statement.samples, isEmpty);
    expect(statement.note, isEmpty);
  });
}
