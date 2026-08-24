import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_desk/core/utils/placeholder_check.dart';

void main() {
  group('placeholdersIn', () {
    test('finds ICU and i18next braces', () {
      expect(PlaceholderCheck.placeholdersIn('Hi {name}'), ['{name}']);
      expect(PlaceholderCheck.placeholdersIn('Hi {{name}}'), ['{name}']);
    });

    test('finds an ICU plural by its argument name', () {
      expect(
        PlaceholderCheck.placeholdersIn('{count, plural, other{# items}}'),
        contains('{count}'),
      );
    });

    test('finds printf styles', () {
      expect(PlaceholderCheck.placeholdersIn('%s and %d'), ['%d', '%s']);
      expect(PlaceholderCheck.placeholdersIn(r'%1$s'), [r'%1$s']);
    });

    test('finds nothing in plain text', () {
      expect(PlaceholderCheck.placeholdersIn('Just words'), isEmpty);
    });

    test('keeps repeats', () {
      expect(PlaceholderCheck.placeholdersIn('{a} {a}'), ['{a}', '{a}']);
    });
  });

  group('missingFrom', () {
    test('reports a dropped placeholder', () {
      expect(
        PlaceholderCheck.missingFrom(
          source: 'You have {count} messages',
          translation: 'Vous avez des messages',
        ),
        ['{count}'],
      );
    });

    test('says nothing when they match', () {
      expect(
        PlaceholderCheck.missingFrom(
          source: 'Hi {name}',
          translation: 'Bonjour {name}',
        ),
        isEmpty,
      );
    });

    test('order does not matter', () {
      expect(
        PlaceholderCheck.missingFrom(
          source: '{a} then {b}',
          translation: '{b} puis {a}',
        ),
        isEmpty,
      );
    });

    test('a repeat used fewer times is still reported', () {
      expect(
        PlaceholderCheck.missingFrom(source: '{a} {a}', translation: '{a}'),
        ['{a}'],
      );
    });
  });

  group('unexpectedIn', () {
    test('catches an invented placeholder', () {
      expect(
        PlaceholderCheck.unexpectedIn(
          source: 'Hi {name}',
          translation: 'Bonjour {nom}',
        ),
        ['{nom}'],
      );
    });
  });

  group('disagrees', () {
    test('a typo shows up as both missing and unexpected', () {
      const source = 'You have {count} messages';
      const typo = 'Vous avez {cout} messages';

      expect(PlaceholderCheck.missingFrom(source: source, translation: typo), [
        '{count}',
      ]);
      expect(PlaceholderCheck.unexpectedIn(source: source, translation: typo), [
        '{cout}',
      ]);
      expect(
        PlaceholderCheck.disagrees(source: source, translation: typo),
        isTrue,
      );
    });

    test('an untranslated cell is not a placeholder problem', () {
      // The grid already reports blanks as missing; flagging them here too
      // would be noise on every empty cell in the file.
      expect(
        PlaceholderCheck.disagrees(source: 'Hi {name}', translation: ''),
        isFalse,
      );
      expect(
        PlaceholderCheck.disagrees(source: 'Hi {name}', translation: '   '),
        isFalse,
      );
    });

    test('a matching translation is quiet', () {
      expect(
        PlaceholderCheck.disagrees(
          source: 'Hi {name}',
          translation: 'Bonjour {name}',
        ),
        isFalse,
      );
    });

    test('a source with no placeholders is quiet', () {
      expect(
        PlaceholderCheck.disagrees(source: 'Home', translation: 'Accueil'),
        isFalse,
      );
    });
  });
}
