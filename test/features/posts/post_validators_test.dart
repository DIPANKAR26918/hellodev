import 'package:flutter_test/flutter_test.dart';
import 'package:hellodev/features/posts/domain/post_validators.dart';

void main() {
  group('post validators', () {
    test('requires a title for project showcases only', () {
      expect(validatePostTitle('', required: true), isNotNull);
      expect(validatePostTitle('', required: false), isNull);
      expect(validatePostTitle('A project', required: true), isNull);
    });

    test('validates post body length and non-empty content', () {
      expect(validatePostBody('   '), isNotNull);
      expect(validatePostBody('A meaningful update'), isNull);
      expect(validatePostBody(List.filled(3001, 'x').join()), isNotNull);
    });

    test('accepts only absolute HTTP and HTTPS URLs', () {
      expect(validatePostUrl('https://github.com/example'), isNull);
      expect(validatePostUrl('http://localhost:3000'), isNull);
      expect(validatePostUrl('github.com/example'), isNotNull);
      expect(validatePostUrl('javascript:alert(1)'), isNotNull);
    });

    test('normalizes duplicates and enforces the eight-item stack limit', () {
      expect(
        normalizeTechStack('Flutter, Dart, flutter, Supabase'),
        ['Flutter', 'Dart', 'Supabase'],
      );
      expect(validateTechStack('Flutter, Dart'), isNull);
      expect(
        validateTechStack('A, B, C, D, E, F, G, H, I'),
        isNotNull,
      );
    });
  });
}
