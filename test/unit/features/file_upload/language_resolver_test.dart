import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_desk/features/file_upload/domain/language_resolver.dart';

/// Resolving a file to a locale is the gate every import passes through:
/// a file that resolves to nothing is skipped, so getting this wrong makes
/// a project look empty rather than look broken.
void main() {
  String? resolve(String fileName, [String parentDir = '']) =>
      resolveLanguage(fileName: fileName, parentDirName: parentDir);

  group('plain locale file names', () {
    test('a bare code resolves', () {
      expect(resolve('fr.json'), 'fr');
      expect(resolve('en.json'), 'en');
    });

    test('extra extensions are ignored', () {
      expect(resolve('en.intl.json'), 'en');
    });

    test('a region or script suffix is dropped', () {
      expect(resolve('pt-BR.json'), 'pt');
      expect(resolve('pt_BR.json'), 'pt');
      expect(resolve('zh-hans.json'), 'zh');
    });

    test('case does not matter', () {
      expect(resolve('FR.json'), 'fr');
    });
  });

  group('prefixed file names', () {
    // Flutter's own template ships lib/l10n/app_en.arb, and plenty of JSON
    // projects use messages_en.json. Taking the first segment would test
    // "app" and resolve to nothing, which is what used to happen.
    test('a locale trailing a prefix resolves', () {
      expect(resolve('app_en.json'), 'en');
      expect(resolve('messages_fr.json'), 'fr');
      expect(resolve('strings-de.json'), 'de');
    });

    test('a prefix and a region together still resolve', () {
      expect(resolve('app_en_US.json'), 'en');
    });

    test('the leading segment still wins when it is a locale', () {
      // en_GB must resolve to en, never to whatever trails it.
      expect(resolve('en_GB.json'), 'en');
    });
  });

  group('locale directories', () {
    test('the parent folder resolves when the file name cannot', () {
      expect(resolve('common.json', 'en'), 'en');
      expect(resolve('errors.json', 'fr'), 'fr');
    });

    test('the file name wins over the folder', () {
      expect(resolve('de.json', 'en'), 'de');
    });
  });

  group('rejections', () {
    test('an unrelated file resolves to nothing', () {
      expect(resolve('package.json'), isNull);
      expect(resolve('tsconfig.json'), isNull);
      expect(resolve('common.json'), isNull);
    });

    test('an unsupported locale resolves to nothing', () {
      expect(resolve('xx.json'), isNull);
    });

    test('an empty name resolves to nothing', () {
      expect(resolve(''), isNull);
    });
  });

  group('languageStemOf', () {
    test('strips directories and everything after the first dot', () {
      expect(languageStemOf('a/b/en.json'), 'en');
      expect(languageStemOf(r'a\b\en.json'), 'en');
      expect(languageStemOf('EN.intl.json'), 'en');
    });
  });
}
