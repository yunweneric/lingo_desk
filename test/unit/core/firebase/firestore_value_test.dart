import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_desk/core/firebase/firestore_value.dart';

/// Every cloud read and write passes through this codec, so a mistake here
/// corrupts translations rather than merely failing.
void main() {
  group('round trips', () {
    test('the types the app actually stores survive intact', () {
      final now = DateTime.utc(2026, 8, 24, 6, 30);
      final cases = <String, Object?>{
        'string': 'hello',
        'empty string': '',
        'int': 42,
        'zero': 0,
        'bool': true,
        'null': null,
        'list': ['a', 'b'],
        'map': {'en': 'Home', 'fr': 'Accueil'},
        'nested map': {
          'nav': {'home': 'Home'},
        },
        'timestamp': now,
      };

      cases.forEach((label, value) {
        final decoded = FirestoreValue.decode(FirestoreValue.encode(value));
        expect(decoded, value, reason: label);
      });
    });

    test('a whole document round trips', () {
      final data = <String, Object?>{
        'name': 'Customer Portal',
        'keyCount': 128,
        'targetLanguages': ['fr', 'de'],
        'entries': {
          'nav.home': {'en': 'Home'},
        },
      };

      final decoded = FirestoreValue.fieldsOf(FirestoreValue.document(data));
      expect(decoded, data);
    });
  });

  group('wire format', () {
    test('integers travel as strings, as Firestore requires', () {
      // JSON numbers cannot represent every 64-bit integer exactly, which
      // is why Firestore tags them as strings.
      expect(FirestoreValue.encode(7), {'integerValue': '7'});
    });

    test('timestamps are UTC RFC 3339', () {
      final encoded = FirestoreValue.encode(DateTime.utc(2026, 1, 2, 3, 4, 5));
      expect(encoded['timestampValue'], '2026-01-02T03:04:05.000Z');
    });

    test('a document is wrapped in fields', () {
      expect(FirestoreValue.document({'a': 'b'}), {
        'fields': {
          'a': {'stringValue': 'b'},
        },
      });
    });
  });

  group('tolerating the unexpected', () {
    test('an unknown tag decodes to null rather than throwing', () {
      // A document written by a newer build must not break an older one.
      expect(FirestoreValue.decode({'geoPointValue': {}}), isNull);
      expect(FirestoreValue.decode('not a map'), isNull);
      expect(FirestoreValue.decode(null), isNull);
    });

    test('a document with no fields reads as empty', () {
      expect(FirestoreValue.fieldsOf({}), isEmpty);
      expect(FirestoreValue.fieldsOf({'fields': 'wrong type'}), isEmpty);
    });

    test('an unsupported type is rejected loudly on the way out', () {
      // Silently dropping it would write an incomplete document.
      expect(() => FirestoreValue.encode(Object()), throwsArgumentError);
    });
  });

  group('idOf', () {
    test('takes the last segment of a document name', () {
      expect(
        FirestoreValue.idOf({
          'name': 'projects/p/databases/(default)/documents/users/u/apps/abc',
        }),
        'abc',
      );
    });

    test('a missing name is empty, not a crash', () {
      expect(FirestoreValue.idOf({}), '');
      expect(FirestoreValue.idOf({'name': 42}), '');
    });
  });
}
