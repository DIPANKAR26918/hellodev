import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/posts/domain/developer_post.dart';

void main() {
  group('DeveloperPost.fromMap', () {
    test('maps a post and its joined public author profile', () {
      final timestamp = '2026-12-17T06:00:00.000Z';
      final post = DeveloperPost.fromMap({
        'id': 'post-id',
        'author_id': 'author-id',
        'post_type': 'project_showcase',
        'title': 'HelloDev',
        'body': 'A social app for developers.',
        'repository_url': 'https://github.com/example/hellodev',
        'project_url': null,
        'tech_stack': ['Flutter', 'Supabase'],
        'created_at': timestamp,
        'author': {
          'id': 'author-id',
          'username': 'builder_one',
          'display_name': 'Builder One',
          'avatar_url': null,
        },
      });

      expect(post.id, 'post-id');
      expect(post.authorId, 'author-id');
      expect(post.authorUsername, 'builder_one');
      expect(post.authorDisplayName, 'Builder One');
      expect(post.type, DeveloperPostType.projectShowcase);
      expect(post.title, 'HelloDev');
      expect(post.techStack, ['Flutter', 'Supabase']);
      expect(post.createdAt, DateTime.parse(timestamp).toLocal());
    });

    test('uses safe fallbacks for a missing author relation', () {
      final post = DeveloperPost.fromMap({
        'id': 'post-id',
        'author_id': 'author-id',
        'post_type': 'unexpected',
        'body': 'A short update.',
        'created_at': '2026-12-17T06:00:00Z',
      });

      expect(post.authorUsername, 'developer');
      expect(post.authorDisplayName, 'Developer');
      expect(post.type, DeveloperPostType.technicalDiscussion);
    });
  });
}
