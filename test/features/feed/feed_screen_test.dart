import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/app/theme/app_theme.dart';
import 'package:hellodev/core/providers/supabase_client_provider.dart';
import 'package:hellodev/features/feed/presentation/feed_screen.dart';
import 'package:hellodev/features/social/application/social_providers.dart';
import 'package:hellodev/features/social/domain/social_models.dart';

SocialPost _makePost({
  required String id,
  required String postType,
  required String title,
  String authorId = 'other-user',
  String? repositoryUrl,
  String? projectUrl,
  List<String> techStack = const <String>[],
  List<String> topics = const <String>[],
}) {
  return SocialPost(
    id: id,
    authorId: authorId,
    authorUsername: 'builder_$id',
    authorDisplayName: 'Builder $id',
    authorAvatarUrl: null,
    format: SocialPostFormat.post,
    postType: postType,
    title: title,
    caption: 'Shipping real features in public.',
    media: const <SocialMediaItem>[],
    likesCount: 12,
    commentsCount: 3,
    repostsCount: 1,
    viewsCount: 100,
    isLiked: false,
    isSaved: false,
    isReposted: false,
    isFollowing: false,
    createdAt: DateTime(2026, 12, 18, 10),
    repositoryUrl: repositoryUrl,
    projectUrl: projectUrl,
    techStack: techStack,
    topics: topics,
  );
}

SocialStory _makeStory({
  required String id,
  required String authorId,
  required String displayName,
  required DateTime createdAt,
  required bool isViewed,
}) {
  return SocialStory(
    id: id,
    authorId: authorId,
    authorUsername: authorId,
    authorDisplayName: displayName,
    authorAvatarUrl: null,
    mediaType: SocialMediaType.image,
    mediaUrl: 'https://example.com/$id.jpg',
    caption: '',
    createdAt: createdAt,
    expiresAt: createdAt.add(const Duration(hours: 20)),
    isViewed: isViewed,
  );
}

HomeLandingData _home({
  List<SocialStory> stories = const <SocialStory>[],
  List<SocialPost> posts = const <SocialPost>[],
  String feedMode = 'recommended',
}) {
  return HomeLandingData(
    profile: null,
    stories: stories,
    feedMode: feedMode,
    posts: posts,
  );
}

Future<void> _pumpReady(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
}

void main() {
  testWidgets(
    'FeedScreen renders social-first dev feed and filters cleanly by post type',
    (tester) async {
      final posts = [
        _makePost(
          id: '1',
          postType: 'build_log',
          title: 'Day 14: Realtime feed polish',
          techStack: const ['Flutter', 'Supabase'],
          topics: const ['mobile'],
        ),
        _makePost(
          id: '2',
          postType: 'collaboration_request',
          title: 'Need a Dart engineer for offline sync',
          repositoryUrl: 'https://github.com/DIPANKAR26918/hellodev',
          projectUrl: 'https://hellodev.app',
          techStack: const ['Dart', 'Postgres'],
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseClientProvider.overrideWithValue(null),
            homeLandingProvider.overrideWith((ref) async => _home(posts: posts)),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: ThemeMode.dark,
            home: const Scaffold(body: FeedScreen()),
          ),
        ),
      );
      await _pumpReady(tester);

      expect(find.text('You'), findsNothing);
      expect(find.text('Your profile'), findsOneWidget);
      expect(find.text('Your circle'), findsNothing);
      expect(find.text('Share a build…'), findsOneWidget);
      expect(find.text('For you'), findsOneWidget);
      expect(find.text('Following'), findsOneWidget);
      expect(find.byTooltip('Sort feed'), findsOneWidget);
      expect(find.byTooltip('Filter posts'), findsOneWidget);
      expect(find.text('Build logs'), findsNothing);

      await tester.tap(find.byTooltip('Sort feed'));
      await _pumpReady(tester);
      expect(find.text('Recommended'), findsOneWidget);
      expect(find.text('Latest'), findsOneWidget);
      await tester.tap(find.text('Recommended'));
      await _pumpReady(tester);

      await tester.tap(find.byTooltip('Filter posts'));
      await _pumpReady(tester);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Build logs'), findsOneWidget);
      expect(find.text('Showcases'), findsOneWidget);
      expect(find.text('Collab'), findsOneWidget);
      expect(find.text('Discussions'), findsOneWidget);
      await tester.tap(find.text('All'));
      await _pumpReady(tester);

      // SliverList builds only the posts near the viewport. Check the first
      // card, then scroll to the next card before asserting its content.
      expect(find.text('Day 14: Realtime feed polish'), findsOneWidget);
      expect(find.text('Build log'), findsOneWidget);
      expect(find.text('Flutter'), findsOneWidget);
      expect(find.text('Supabase'), findsOneWidget);
      // The slimmer Home header exposes more of the next post, so the
      // neighboring card may already be built in the sliver cache.
      expect(find.text('Follow'), findsAtLeastNWidgets(1));

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await _pumpReady(tester);

      expect(
        find.text('Need a Dart engineer for offline sync'),
        findsOneWidget,
      );
      expect(find.text('Collab call'), findsOneWidget);
      // The first card can remain mounted in the sliver cache while scrolling.
      expect(find.text('Follow'), findsNWidgets(2));
      expect(
        find.text('Repo · github.com/DIPANKAR26918/hellodev'),
        findsOneWidget,
      );
      expect(find.text('Live demo · hellodev.app'), findsOneWidget);
      expect(find.text('Connect'), findsOneWidget);

      await tester.tap(find.byTooltip('Filter posts'));
      await _pumpReady(tester);
      await tester.tap(find.text('Collab'));
      await _pumpReady(tester);

      expect(find.text('Day 14: Realtime feed polish'), findsNothing);
      expect(
        find.text('Need a Dart engineer for offline sync'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Filter posts'));
      await _pumpReady(tester);
      await tester.tap(find.text('Discussions'));
      await _pumpReady(tester);

      expect(find.text('No discussions yet'), findsOneWidget);
      expect(find.text('Clear filter'), findsOneWidget);

      await tester.tap(find.text('Clear filter'));
      await _pumpReady(tester);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
      await _pumpReady(tester);
      expect(find.text('Day 14: Realtime feed polish'), findsOneWidget);
    },
  );

  testWidgets('story rail prioritizes unseen and recently updated creators', (
    tester,
  ) async {
    final stories = [
      _makeStory(
        id: 'older-unseen-story',
        authorId: 'older-builder',
        displayName: 'Older unseen',
        createdAt: DateTime(2026, 12, 18, 8),
        isViewed: false,
      ),
      _makeStory(
        id: 'newest-unseen-story',
        authorId: 'newer-builder',
        displayName: 'Newest unseen',
        createdAt: DateTime(2026, 12, 18, 10),
        isViewed: false,
      ),
      _makeStory(
        id: 'recent-viewed-story',
        authorId: 'viewed-builder',
        displayName: 'Recently viewed',
        createdAt: DateTime(2026, 12, 18, 11),
        isViewed: true,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supabaseClientProvider.overrideWithValue(null),
          homeLandingProvider.overrideWith((ref) async => _home(stories: stories)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: FeedScreen()),
        ),
      ),
    );
    await _pumpReady(tester);

    final newestX = tester.getTopLeft(find.text('Newest unseen')).dx;
    final olderX = tester.getTopLeft(find.text('Older unseen')).dx;
    final viewedX = tester.getTopLeft(find.text('Recently viewed')).dx;

    expect(newestX, lessThan(olderX));
    expect(olderX, lessThan(viewedX));
  });

  testWidgets('Home bootstrap exposes a working retry action on failure', (
    tester,
  ) async {
    var attempts = 0;

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          supabaseClientProvider.overrideWithValue(null),
          homeLandingProvider.overrideWith((ref) async {
            attempts++;
            if (attempts == 1) {
              throw Exception('temporary network failure');
            }
            return _home();
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: FeedScreen()),
        ),
      ),
    );
    await _pumpReady(tester);

    expect(find.text('HelloDev could not load your Home.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(attempts, 1);

    await tester.tap(find.text('Try again'));
    await _pumpReady(tester);

    expect(attempts, 2);
    expect(find.text('HelloDev could not load your Home.'), findsNothing);
    expect(find.text('Your profile'), findsOneWidget);
  });

  testWidgets('Home retry recovers the feed and the rest of the landing data', (
    tester,
  ) async {
    var attempts = 0;
    final posts = [
      _makePost(
        id: 'retry',
        postType: 'build_log',
        title: 'Recovered after retry',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          supabaseClientProvider.overrideWithValue(null),
          homeLandingProvider.overrideWith((ref) async {
            attempts++;
            if (attempts == 1) {
              throw Exception('temporary network failure');
            }
            return _home(posts: posts);
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: FeedScreen()),
        ),
      ),
    );
    await _pumpReady(tester);

    expect(find.text('HelloDev could not load your Home.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(attempts, 1);

    await tester.tap(find.text('Try again'));
    await _pumpReady(tester);

    expect(attempts, 2);
    expect(find.text('Recovered after retry'), findsOneWidget);
    expect(find.text('HelloDev could not load your Home.'), findsNothing);
  });
}
