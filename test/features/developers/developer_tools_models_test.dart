import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/developers/domain/developer_tools_models.dart';

void main() {
  group('DeveloperSearchFilters', () {
    test('compares filters by their values', () {
      const first = DeveloperSearchFilters(
        query: 'flutter',
        skills: ['Flutter', 'Dart'],
        roles: ['Mobile'],
        verifiedOnly: true,
        availability: 'open',
      );
      const same = DeveloperSearchFilters(
        query: 'flutter',
        skills: ['Flutter', 'Dart'],
        roles: ['Mobile'],
        verifiedOnly: true,
        availability: 'open',
      );
      const different = DeveloperSearchFilters(query: 'flutter');

      expect(first, same);
      expect(first.hashCode, same.hashCode);
      expect(first, isNot(different));
    });
  });

  group('DeveloperDirectoryEntry', () {
    test('parses discovery and project-match metadata', () {
      final entry = DeveloperDirectoryEntry.fromMap({
        'user_id': 'developer-1',
        'username': 'sam_dev',
        'display_name': 'Sam Developer',
        'bio': 'Builds mobile products.',
        'avatar_url': 'https://example.com/avatar.png',
        'tech_stack': ['Flutter', 'Dart'],
        'collaboration_roles': ['Mobile'],
        'availability_status': 'open',
        'is_verified': true,
        'match_score': 38,
        'matched_skills': ['flutter', 'dart'],
        'matched_roles': ['mobile'],
      });

      expect(entry.id, 'developer-1');
      expect(entry.isVerified, isTrue);
      expect(entry.matchScore, 38);
      expect(entry.matchedSkills, ['flutter', 'dart']);
      expect(entry.collaborationRoles, ['Mobile']);
    });
  });

  test('parses curated portfolio items', () {
    final item = DeveloperPortfolioItem.fromMap({
      'id': 'portfolio-1',
      'user_id': 'developer-1',
      'title': 'HelloDev',
      'summary': 'A builder-first developer community.',
      'category': 'project',
      'repository_url': 'https://github.com/example/hellodev',
      'demo_url': 'https://example.com',
      'tech_stack': ['Flutter', 'Supabase'],
      'is_featured': true,
      'created_at': '2026-12-20T13:00:00Z',
    });

    expect(item.title, 'HelloDev');
    expect(item.isFeatured, isTrue);
    expect(item.techStack, ['Flutter', 'Supabase']);
  });
}
