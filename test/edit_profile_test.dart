import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/profile_validators.dart';

void main() {
  group('Edit Profile - name validation', () {
    test('rejects an empty name', () {
      expect(validateProfileName(''), isNotNull);
    });

    test('rejects a whitespace-only name', () {
      expect(validateProfileName('   '), isNotNull);
    });

    test('accepts a valid name', () {
      expect(validateProfileName('Asma Al Abri'), isNull);
    });
  });

  group('Edit Profile - email validation', () {
    test('rejects an empty email', () {
      expect(validateProfileEmail(''), isNotNull);
    });

    test('rejects an email without @', () {
      expect(validateProfileEmail('asmaexample.com'), isNotNull);
    });

    test('rejects an email without a dot', () {
      expect(validateProfileEmail('asma@example'), isNotNull);
    });

    test('accepts a valid email', () {
      expect(validateProfileEmail('asma@example.com'), isNull);
    });
  });
}