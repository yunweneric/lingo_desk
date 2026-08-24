import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_desk/core/localization/export.dart';
import 'package:lingo_desk/features/translation_editor/data/datasources/file_export_data_source.dart';
import 'package:lingo_desk/features/translation_editor/data/datasources/translation_local_data_source.dart';
import 'package:lingo_desk/features/translation_editor/data/repositories/translation_repository_impl.dart';
import 'package:lingo_desk/features/translation_editor/domain/translation_replacer.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TranslationReplacer', () {
    test('replaces every occurrence', () {
      expect(
        TranslationReplacer.apply(
          text: 'Acme and Acme',
          find: 'Acme',
          replaceWith: 'Globex',
        ),
        'Globex and Globex',
      );
    });

    test('is literal, not a regular expression', () {
      // A stray "." silently matching every character is exactly the
      // mistake that is invisible until it ships.
      expect(
        TranslationReplacer.apply(
          text: 'a.b and axb',
          find: 'a.b',
          replaceWith: 'X',
        ),
        'X and axb',
      );
    });

    test('honours case sensitivity', () {
      expect(
        TranslationReplacer.apply(
          text: 'Acme acme',
          find: 'acme',
          replaceWith: 'X',
        ),
        'Acme X',
      );
      expect(
        TranslationReplacer.apply(
          text: 'Acme acme',
          find: 'acme',
          replaceWith: 'X',
          matchCase: false,
        ),
        'X X',
      );
    });

    test('an empty search changes nothing', () {
      // Otherwise an empty box would rewrite every value in the file.
      expect(
        TranslationReplacer.apply(text: 'abc', find: '', replaceWith: 'X'),
        'abc',
      );
      expect(
        TranslationReplacer.countMatches(
          values: ['a', 'b'],
          find: '',
          replaceWith: 'X',
        ),
        0,
      );
    });

    test('the preview counts exactly what would change', () {
      expect(
        TranslationReplacer.countMatches(
          values: ['Acme', 'nothing', 'Acme too'],
          find: 'Acme',
          replaceWith: 'Globex',
        ),
        2,
      );
    });

    test('a replace that is a no-op does not count', () {
      expect(
        TranslationReplacer.countMatches(
          values: ['Acme'],
          find: 'Acme',
          replaceWith: 'Acme',
        ),
        0,
      );
    });
  });

  group('replaceInValues', () {
    late TranslationRepositoryImpl repository;
    late TranslationLocalDataSource local;
    const appId = 'app-1';

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await AppLocalization.ensureInitialized();
      local = TranslationLocalDataSourceImpl(
        preferences: await SharedPreferences.getInstance(),
      );
      repository = TranslationRepositoryImpl(
        localDataSource: local,
        fileExportDataSource: const FileExportDataSourceImpl(),
      );
      await local.saveEntries(appId, {
        'a': {'en': 'Acme portal', 'fr': 'Portail Acme'},
        'b': {'en': 'No match', 'fr': 'Acme aussi'},
      });
    });

    test('replaces across the chosen languages only', () async {
      final result = await repository.replaceInValues(
        appId: appId,
        find: 'Acme',
        replaceWith: 'Globex',
        languages: ['en'],
      );

      expect(result.getOrElse(() => -1), 1);
      final entries = await local.getEntries(appId);
      expect(entries['a']!['en'], 'Globex portal');
      expect(entries['a']!['fr'], 'Portail Acme', reason: 'fr not selected');
    });

    test('replaces across several languages at once', () async {
      final result = await repository.replaceInValues(
        appId: appId,
        find: 'Acme',
        replaceWith: 'Globex',
        languages: ['en', 'fr'],
      );

      expect(result.getOrElse(() => -1), 3);
      final entries = await local.getEntries(appId);
      expect(entries['a']!['fr'], 'Portail Globex');
      expect(entries['b']!['fr'], 'Globex aussi');
      expect(entries['b']!['en'], 'No match', reason: 'untouched');
    });

    test('an empty search is refused rather than destructive', () async {
      final result = await repository.replaceInValues(
        appId: appId,
        find: '',
        replaceWith: 'X',
        languages: ['en', 'fr'],
      );

      expect(result.getOrElse(() => -1), 0);
      expect((await local.getEntries(appId))['a']!['en'], 'Acme portal');
    });

    test('no languages selected changes nothing', () async {
      final result = await repository.replaceInValues(
        appId: appId,
        find: 'Acme',
        replaceWith: 'X',
        languages: const [],
      );
      expect(result.getOrElse(() => -1), 0);
    });

    test('reports zero when nothing matches', () async {
      final result = await repository.replaceInValues(
        appId: appId,
        find: 'Nonexistent',
        replaceWith: 'X',
        languages: ['en', 'fr'],
      );
      expect(result.getOrElse(() => -1), 0);
    });
  });
}
