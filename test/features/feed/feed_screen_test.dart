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

Future<void> _pumpReady(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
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
            storiesProvider.overrideWith((ref) async => const <SocialStory>[]),
            recommendedFeedProvider.overrideWith((ref) async => posts),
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

      // Home now uses a creator-first composer and a compact feed toolbar.
      expect(find.text('You'), findsOneWidget);
      expect(find.text('Your circle'), findsOneWidget);
      expect(find.text("What's on your workbench?"), findsOneWidget);
      expect(find.text('For you'), findsOneWidget);
      expect(find.text('Following'), findsOneWidget);
      expect(find.byTooltip('Feed order'), findsOneWidget);
      expect(find.byTooltip('Filter posts'), findsOneWidget);
      expect(find.text('Build logs'), findsNothing);

      // Post-type filters live in a focused sheet instead of a second chip rail.
      await tester.tap(find.byTooltip('Filter posts'));
      await _pumpReady(tester);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Build logs'), findsOneWidget);
      expect(find.text('Showcases'), findsOneWidget);
      expect(find.text('Collab'), findsOneWidget);
      expect(find.text('Discussions'), findsOneWidget);
      await tester.tap(find.text('All'));
      await _pumpReady(tester);

      // Both posts and their dev-social metadata are visible.
      expect(find.text('Day 14: Realtime feed polish'), findsOneWidget);
      expect(
        find.text('Need a Dart engineer for offline sync'),
        findsOneWidget,
      );
      expect(find.text('Build log'), findsOneWidget);
      expect(find.text('Collab call'), findsOneWidget);
      expect(find.text('Follow'), findsNWidgets(2));
      expect(find.text('Flutter'), findsOneWidget);
      expect(find.text('Supabase'), findsOneWidget);
      expect(
        find.text('Repo · github.com/DIPANKAR26918/hellodev'),
        findsOneWidget,
      );
      expect(find.text('Live demo · hellodev.app'), findsOneWidget);
      expect(find.text('Connect'), findsOneWidget);

      // Filter to Collab calls only.
      await tester.tap(find.byTooltip('Filter posts'));
      await _pumpReady(tester);
      await tester.tap(find.text('Collab'));
      await _pumpReady(tester);

      expect(find.text('Day 14: Realtime feed polish'), findsNothing);
      expect(
        find.text('Need a Dart engineer for offline sync'),
        findsOneWidget,
      );

      // Filter to Discussions (0 items) -> empty filter state + reset.
      await tester.tap(find.byTooltip('Filter posts'));
      await _pumpReady(tester);
      await tester.tap(find.text('Discussions'));
      await _pumpReady(tester);

      expect(find.text('No discussions yet'), findsOneWidget);
      expect(find.text('Clear filter'), findsOneWidget);

      await tester.tap(find.text('Clear filter'));
      await _pumpReady(tester);

      expect(find.text('Day 14: Realtime feed polish'), findsOneWidget);
      expect(
        find.text('Need a Dart engineer for offline sync'),
        findsOneWidget,
      );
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
          storiesProvider.overrideWith((ref) async => stories),
          recommendedFeedProvider.overrideWith(
            (ref) async => const <SocialPost>[],
          ),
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

  testWidgets('story error state exposes a working retry action', (
    tester,
  ) async {
    var attempts = 0;

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          supabaseClientProvider.overrideWithValue(null),
          storiesProvider.overrideWith((ref) async {
            attempts++;
            if (attempts == 1) throw Exception('temporary network failure');
            return const <SocialStory>[];
          }),
          recommendedFeedProvider.overrideWith(
            (ref) async => const <SocialPost>[],
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: FeedScreen()),
        ),
      ),
    );
    await _pumpReady(tester);

    expect(find.text('Stories unavailable'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(attempts, 1);

    await tester.tap(find.text('Retry'));
    await _pumpReady(tester);

    expect(attempts, 2);
    expect(find.text('Stories unavailable'), findsNothing);
    expect(find.text('You'), findsOneWidget);
  });

  testWidgets('feed retry reruns the failed feed request', (tester) async {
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
          storiesProvider.overrideWith((ref) async => const <SocialStory>[]),
          recommendedFeedProvider.overrideWith((ref) async {
            attempts++;
            if (attempts == 1) throw Exception('temporary network failure');
            return posts;
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: FeedScreen()),
        ),
      ),
    );
    await _pumpReady(tester);

    expect(find.text("Couldn't load posts"), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(attempts, 1);

    await tester.tap(find.text('Retry'));
    await _pumpReady(tester);

    expect(attempts, 2);
    expect(find.text('Recovered after retry'), findsOneWidget);
    expect(find.text("Couldn't load posts"), findsNothing);
  });
}
