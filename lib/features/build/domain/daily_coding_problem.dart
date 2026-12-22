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
