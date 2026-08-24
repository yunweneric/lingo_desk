import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_desk/core/errors/failures.dart';
import 'package:lingo_desk/core/localization/export.dart';
import 'package:lingo_desk/features/translation_editor/data/datasources/translation_local_data_source.dart';
import 'package:lingo_desk/features/translation_editor/data/repositories/translation_repository_impl.dart';
import 'package:lingo_desk/features/translation_editor/data/datasources/file_export_data_source.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Renaming has to carry every language across. Getting it wrong loses the
/// translations, which are the expensive part — the key is just a label.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
      'nav.hom': {'en': 'Home', 'fr': 'Accueil'},
      'nav.about': {'en': 'About'},
    });
  });

  Future<Map<String, Map<String, String>>> stored() => local.getEntries(appId);

  test('carries every language across', () async {
    final result = await repository.renameKey(appId, 'nav.hom', 'nav.home');
    expect(result.isRight(), isTrue);

    final entries = await stored();
    expect(entries.containsKey('nav.hom'), isFalse);
    expect(entries['nav.home'], {'en': 'Home', 'fr': 'Accueil'});
  });

  test('leaves the other keys alone', () async {
    await repository.renameKey(appId, 'nav.hom', 'nav.home');
    expect((await stored())['nav.about'], {'en': 'About'});
  });

  test('refuses to overwrite an existing key', () async {
    // Merging silently would drop a whole column of translations with
    // nothing to undo it.
    final result = await repository.renameKey(appId, 'nav.hom', 'nav.about');

    expect(result.isLeft(), isTrue);
    result.fold((f) => expect(f, isA<ValidationFailure>()), (_) => fail('!'));
    final entries = await stored();
    expect(entries['nav.hom'], isNotNull, reason: 'original must survive');
    expect(entries['nav.about'], {'en': 'About'}, reason: 'target untouched');
  });

  test('refuses a malformed key', () async {
    for (final bad in ['', '   ', 'nav..home', 'nav home', 'nav.']) {
      final result = await repository.renameKey(appId, 'nav.hom', bad);
      expect(result.isLeft(), isTrue, reason: 'accepted "$bad"');
    }
    expect((await stored()).containsKey('nav.hom'), isTrue);
  });

  test('fails when the key does not exist', () async {
    final result = await repository.renameKey(appId, 'missing', 'other');
    expect(result.isLeft(), isTrue);
  });

  test('renaming to itself is a no-op, not an error', () async {
    final result = await repository.renameKey(appId, 'nav.hom', 'nav.hom');
    expect(result.isRight(), isTrue);
    expect((await stored())['nav.hom'], {'en': 'Home', 'fr': 'Accueil'});
  });

  test('surrounding whitespace is trimmed', () async {
    final result = await repository.renameKey(appId, 'nav.hom', '  nav.home ');
    expect(result.isRight(), isTrue);
    expect((await stored()).containsKey('nav.home'), isTrue);
  });
}
