class DeveloperPlatformAccount {
  const DeveloperPlatformAccount({
    required this.id,
    required this.platform,
    required this.handle,
    required this.profileUrl,
    required this.lastSyncedAt,
    required this.acceptedProblems,
    required this.easySolved,
    required this.mediumSolved,
    required this.hardSolved,
    required this.rating,
    required this.maxRating,
    required this.reputation,
    required this.answerCount,
    required this.questionCount,
    required this.contestCount,
    required this.activeDays,
    required this.platformPoints,
    required this.ownershipVerified,
  });

  final String id;
  final String platform;
  final String handle;
  final String profileUrl;
  final DateTime? lastSyncedAt;
  final int acceptedProblems;
  final int easySolved;
  final int mediumSolved;
  final int hardSolved;
  final int rating;
  final int maxRating;
  final int reputation;
  final int answerCount;
  final int questionCount;
  final int contestCount;
  final int activeDays;
  final int platformPoints;
  final bool ownershipVerified;

  String get label => switch (platform) {
    'leetcode' => 'LeetCode',
    'codeforces' => 'Codeforces',
    'codechef' => 'CodeChef',
    'stackoverflow' => 'Stack Overflow',
    'geeksforgeeks' => 'GeeksforGeeks',
    'hackerrank' => 'HackerRank',
    _ => platform,
  };

  String get metricSummary => switch (platform) {
    'leetcode' => '$acceptedProblems solved · $activeDays active days',
    'codeforces' => '$acceptedProblems recent solves · $rating current / $maxRating peak',
    'codechef' => '$acceptedProblems solved · $rating rating · $maxRating peak',
    'stackoverflow' => '$reputation reputation · $answerCount answers',
    _ => '$platformPoints ranking points',
  };

  factory DeveloperPlatformAccount.fromMap(Map<String, dynamic> row) {
    final rawStats = row['stats'];
    final stats = rawStats is List
        ? (rawStats.isEmpty ? <String, dynamic>{} : Map<String, dynamic>.from(rawStats.first as Map))
        : rawStats is Map
            ? Map<String, dynamic>.from(rawStats)
            : const <String, dynamic>{};
    int value(String key) => (stats[key] as num?)?.toInt() ?? 0;
    return DeveloperPlatformAccount(
      id: row['id'] as String,
      platform: row['platform'] as String? ?? '',
      handle: row['handle'] as String? ?? '',
      profileUrl: row['profile_url'] as String? ?? '',
      lastSyncedAt: DateTime.tryParse(stats['last_synced_at']?.toString() ?? '')?.toLocal(),
      acceptedProblems: value('accepted_problems'),
      easySolved: value('easy_solved'),
      mediumSolved: value('medium_solved'),
      hardSolved: value('hard_solved'),
      rating: value('rating'),
      maxRating: value('max_rating'),
      reputation: value('reputation'),
      answerCount: value('answer_count'),
      questionCount: value('question_count'),
      contestCount: value('contest_count'),
      activeDays: value('active_days'),
      platformPoints: value('platform_points'),
      ownershipVerified: row['ownership_verified'] == true,
    );
  }
}

class DeveloperRankSnapshot {
  const DeveloperRankSnapshot({
    required this.appPoints,
    required this.platformPoints,
    required this.totalPoints,
    required this.acceptedSolutions,
    required this.questionsAsked,
    required this.solutionsShared,
    required this.projectsJoined,
    required this.missionsSubmitted,
    required this.postsPublished,
    required this.liveSessionsHosted,
  });

  final int appPoints;
  final int platformPoints;
  final int totalPoints;
  final int acceptedSolutions;
  final int questionsAsked;
  final int solutionsShared;
  final int projectsJoined;
  final int missionsSubmitted;
  final int postsPublished;
  final int liveSessionsHosted;

  factory DeveloperRankSnapshot.fromMap(Map<String, dynamic> row) {
    int value(String key) => (row[key] as num?)?.toInt() ?? 0;
    return DeveloperRankSnapshot(
      appPoints: value('app_points'),
      platformPoints: value('platform_points'),
      totalPoints: value('total_points'),
      acceptedSolutions: value('accepted_solutions'),
      questionsAsked: value('questions_asked'),
      solutionsShared: value('solutions_shared'),
      projectsJoined: value('projects_joined'),
      missionsSubmitted: value('missions_submitted'),
      postsPublished: value('posts_published'),
      liveSessionsHosted: value('live_sessions_hosted'),
    );
  }

  const DeveloperRankSnapshot.empty()
      : appPoints = 0,
        platformPoints = 0,
        totalPoints = 0,
        acceptedSolutions = 0,
        questionsAsked = 0,
        solutionsShared = 0,
        projectsJoined = 0,
        missionsSubmitted = 0,
        postsPublished = 0,
        liveSessionsHosted = 0;
}

enum DeveloperRankTier {
  rookie('Rookie', 'Start showing what you can do', 0, 100),
  builder('Builder', 'Turn ideas into working software', 100, 350),
  solver('Problem Solver', 'Help others get unstuck', 350, 800),
  engineer('Engineer', 'Build consistently and contribute', 800, 1600),
  architect('Architect', 'Shape projects and communities', 1600, 3000),
  legend('Legend', 'A record of sustained developer impact', 3000, 3000);

  const DeveloperRankTier(
    this.title,
    this.description,
    this.minimumPoints,
    this.nextPoints,
  );

  final String title;
  final String description;
  final int minimumPoints;
  final int nextPoints;

  static DeveloperRankTier fromPoints(int points) {
    if (points >= 3000) return DeveloperRankTier.legend;
    if (points >= 1600) return DeveloperRankTier.architect;
    if (points >= 800) return DeveloperRankTier.engineer;
    if (points >= 350) return DeveloperRankTier.solver;
    if (points >= 100) return DeveloperRankTier.builder;
    return DeveloperRankTier.rookie;
  }

  double progressFor(int points) {
    if (this == DeveloperRankTier.legend) return 1;
    final span = nextPoints - minimumPoints;
    return ((points - minimumPoints) / span).clamp(0.0, 1.0).toDouble();
  }

  int remainingFor(int points) => this == DeveloperRankTier.legend
      ? 0
      : (nextPoints - points).clamp(0, nextPoints).toInt();
}


class DeveloperContributionEvent {
  const DeveloperContributionEvent({
    required this.id,
    required this.eventType,
    required this.points,
    required this.createdAt,
  });

  final String id;
  final String eventType;
  final int points;
  final DateTime createdAt;

  String get title => switch (eventType) {
    'accepted_solution' => 'Your solution was accepted',
    'project_collaboration' => 'Joined a project team',
    'mission_submission' => 'Submitted a developer challenge',
    _ => 'Developer contribution',
  };

  String get description => switch (eventType) {
    'accepted_solution' => 'A developer marked your answer as the accepted solution.',
    'project_collaboration' => 'You joined a builder project as a contributor.',
    'mission_submission' => 'You submitted work for a community mission.',
    _ => 'You earned contribution points on HelloDev.',
  };

  factory DeveloperContributionEvent.fromMap(Map<String, dynamic> row) =>
      DeveloperContributionEvent(
        id: row['id'] as String,
        eventType: row['event_type'] as String? ?? '',
        points: (row['points'] as num?)?.toInt() ?? 0,
        createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '')?.toLocal() ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}
