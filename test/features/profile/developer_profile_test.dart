import 'package:flutter_test/flutter_test.dart';

import 'package:hellodev/features/profile/domain/developer_profile.dart';

void main() {
  group('DeveloperProfile follow state', () {
    Map<String, dynamic> profileRow({String? followStatus}) => {
      'id': '8d0b9356-1b39-4d6d-8ea1-0a55b4071991',
      'username': 'builder_dev',
      'display_name': 'Builder Dev',
      'bio': 'Building things.',
      'avatar_url': null,
      'github_url': 'https://github.com/builder-dev',
      'website_url': 'https://builder.dev',
      'tech_stack': <String>['Flutter', 'Rust'],
      'is_private': true,
      if (followStatus != null) 'follow_status': followStatus,
    };

    test('defaults to no follow relationship', () {
      final profile = DeveloperProfile.fromMap(profileRow());

      expect(profile.followStatus, 'none');
      expect(profile.isFollowing, isFalse);
      expect(profile.hasPendingFollowRequest, isFalse);
    });

    test('recognizes an accepted follow', () {
      final profile = DeveloperProfile.fromMap(
        profileRow(followStatus: 'accepted'),
      );

      expect(profile.isFollowing, isTrue);
      expect(profile.hasPendingFollowRequest, isFalse);
    });

    test('recognizes a pending private-account request', () {
      final profile = DeveloperProfile.fromMap(
        profileRow(followStatus: 'pending'),
      );

      expect(profile.isFollowing, isFalse);
      expect(profile.hasPendingFollowRequest, isTrue);
    });
  });
}
