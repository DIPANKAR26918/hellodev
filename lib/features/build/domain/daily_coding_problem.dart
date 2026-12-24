class DailyCodingProblem {
  const DailyCodingProblem({
    required this.id,
    required this.source,
    required this.sourceProblemId,
    required this.problemDate,
    required this.name,
    required this.sourceUrl,
    required this.rating,
    required this.tags,
    required this.solvedCount,
    required this.featuredScore,
  });

  final String id;
  final String source;
  final String sourceProblemId;
  final DateTime problemDate;
  final String name;
  final String sourceUrl;
  final int? rating;
  final List<String> tags;
  final int solvedCount;
  final double featuredScore;

  String get sourceLabel => switch (source) {
    'codeforces' => 'Codeforces',
    _ => source,
  };

  String get difficultyLabel {
    final value = rating;
    if (value == null) return 'Unrated';
    if (value < 1200) return 'Beginner';
    if (value < 1600) return 'Intermediate';
    if (value < 2000) return 'Advanced';
    return 'Expert';
  }

  factory DailyCodingProblem.fromMap(Map<String, dynamic> row) {
    final rawTags = row['tags'];
    return DailyCodingProblem(
      id: row['id'] as String,
      source: row['source'] as String? ?? 'codeforces',
      sourceProblemId: row['source_problem_id'] as String? ?? '',
      problemDate: DateTime.tryParse(row['problem_date']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      name: row['name'] as String? ?? 'Untitled problem',
      sourceUrl: row['source_url'] as String? ?? '',
      rating: (row['rating'] as num?)?.toInt(),
      tags: rawTags is List
          ? rawTags.map((value) => value.toString()).toList(growable: false)
          : const <String>[],
      solvedCount: (row['solved_count'] as num?)?.toInt() ?? 0,
      featuredScore: (row['featured_score'] as num?)?.toDouble() ?? 0,
    );
  }
}


class DailyProblemSubmission {
  const DailyProblemSubmission({
    required this.submissionId,
    required this.handle,
    required this.language,
    required this.verdict,
    required this.timeConsumedMillis,
    required this.memoryConsumedBytes,
    required this.submittedAt,
    required this.sourceUrl,
  });

  final int submissionId;
  final String handle;
  final String language;
  final String verdict;
  final int timeConsumedMillis;
  final int memoryConsumedBytes;
  final DateTime? submittedAt;
  final String sourceUrl;

  bool get accepted => verdict.toUpperCase() == 'OK';

  factory DailyProblemSubmission.fromMap(Map<String, dynamic> row) {
    int value(String camelCase, String snakeCase) =>
        ((row[camelCase] ?? row[snakeCase]) as num?)?.toInt() ?? 0;
    return DailyProblemSubmission(
      submissionId: value('submissionId', 'source_submission_id'),
      handle: (row['handle'] ?? row['platform_handle'])?.toString() ?? '',
      language: (row['language'] ?? row['programming_language'])?.toString() ??
          'Unknown',
      verdict: row['verdict']?.toString() ?? 'TESTING',
      timeConsumedMillis: value('timeConsumedMillis', 'time_consumed_ms'),
      memoryConsumedBytes: value(
        'memoryConsumedBytes',
        'memory_consumed_bytes',
      ),
      submittedAt: DateTime.tryParse(
        (row['submittedAt'] ?? row['submitted_at'])?.toString() ?? '',
      )?.toLocal(),
      sourceUrl: (row['sourceUrl'] ?? row['source_url'])?.toString() ?? '',
    );
  }
}

class DailyProblemSample {
  const DailyProblemSample({required this.input, required this.output});

  final String input;
  final String output;

  factory DailyProblemSample.fromMap(Map<String, dynamic> row) {
    return DailyProblemSample(
      input: row['input']?.toString() ?? '',
      output: row['output']?.toString() ?? '',
    );
  }
}

class DailyProblemStatement {
  const DailyProblemStatement({
    required this.name,
    required this.timeLimit,
    required this.memoryLimit,
    required this.statement,
    required this.input,
    required this.output,
    required this.samples,
    required this.note,
    this.statementHtml = '',
    this.inputHtml = '',
    this.outputHtml = '',
    this.noteHtml = '',
  });

  final String name;
  final String timeLimit;
  final String memoryLimit;
  final String statement;
  final String input;
  final String output;
  final List<DailyProblemSample> samples;
  final String note;
  final String statementHtml;
  final String inputHtml;
  final String outputHtml;
  final String noteHtml;

  factory DailyProblemStatement.fromMap(Map<String, dynamic> row) {
    final rawSamples = row['samples'];
    return DailyProblemStatement(
      name: row['name']?.toString() ?? '',
      timeLimit: row['timeLimit']?.toString() ?? '',
      memoryLimit: row['memoryLimit']?.toString() ?? '',
      statement: row['statement']?.toString() ?? '',
      input: row['input']?.toString() ?? '',
      output: row['output']?.toString() ?? '',
      samples: rawSamples is List
          ? rawSamples
              .whereType<Map<dynamic, dynamic>>()
              .map((sample) => DailyProblemSample.fromMap(
                    Map<String, dynamic>.from(sample),
                  ))
              .toList(growable: false)
          : const <DailyProblemSample>[],
      note: row['note']?.toString() ?? '',
      statementHtml: row['statementHtml']?.toString() ?? '',
      inputHtml: row['inputHtml']?.toString() ?? '',
      outputHtml: row['outputHtml']?.toString() ?? '',
      noteHtml: row['noteHtml']?.toString() ?? '',
    );
  }
}

