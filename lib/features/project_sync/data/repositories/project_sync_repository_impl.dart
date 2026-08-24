import 'package:dartz/dartz.dart';

import '../../../../core/errors/exceptions.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/sync/export.dart';
import '../../../app_management/domain/entities/app.dart';
import '../../../file_upload/data/datasources/scanned_project_data.dart';
import '../../../file_upload/domain/entities/scanned_project.dart';
import '../../../file_upload/domain/project_grouping.dart';
import '../../../file_upload/domain/repositories/file_upload_repository.dart';
import '../../../file_upload/domain/usecases/parse_translation_file.dart';
import '../../../translation_editor/data/datasources/translation_local_data_source.dart';
import '../../domain/entities/sync_report.dart';
import '../../domain/repositories/project_sync_repository.dart';

class ProjectSyncRepositoryImpl implements ProjectSyncRepository {
  const ProjectSyncRepositoryImpl({
    required this.fileUploadRepository,
    required this.parseTranslationFile,
    required this.translationLocalDataSource,
    required this.snapshotStore,
  });

  final FileUploadRepository fileUploadRepository;
  final ParseTranslationFile parseTranslationFile;
  final TranslationLocalDataSource translationLocalDataSource;
  final EntrySnapshotStore snapshotStore;

  @override
  Future<Either<Failure, SyncReport>> checkForChanges(App app) async {
    final root = app.projectPath ?? '';
    if (root.isEmpty) {
      return Left(
        ValidationFailure(message: LocaleKeys.errorsNoLinkedProject.tr()),
      );
    }

    final scanResult = await fileUploadRepository.scanProjectAt(root);
    return scanResult.fold<Future<Either<Failure, SyncReport>>>(
      (failure) async => Left(failure),
      (data) async {
        // A null payload means the folder is no longer where the app
        // remembers it. Saying so beats reporting every key as deleted.
        if (data == null) {
          return Left(
            FileFailure(
              message: LocaleKeys.errorsProjectFolderMissing.tr(
                namedArgs: {'path': root},
              ),
            ),
          );
        }
        return _report(app, data.rootPath, await _group(data));
      },
    );
  }

  Future<ScannedProject> _group(ScannedProjectData data) =>
      groupScannedProject(data, parseTranslationFile);

  Future<Either<Failure, SyncReport>> _report(
    App app,
    String rootPath,
    ScannedProject project,
  ) async {
    try {
      final tracked = app.allLanguages.toSet();
      final onDisk = project.languages.toSet();
      final synced = tracked.intersection(onDisk);

      final diskEntries = <String, Map<String, String>>{};
      for (final group in project.groups) {
        if (!synced.contains(group.languageCode)) {
          continue;
        }
        group.translations.forEach((key, value) {
          diskEntries.putIfAbsent(key, () => {})[group.languageCode] = value;
        });
      }

      final local = await translationLocalDataSource.getEntries(app.id);
      final snapshot = await _readSnapshot(app.id);
      final isFirstSync = snapshot == null;

      // No baseline yet — an app imported before sync existed. Seeding it
      // from the current local contents means every disk difference shows
      // up for review instead of being applied blind, so the worst case is
      // a noisy first run rather than a silent overwrite.
      final base = snapshot?.entries ?? local;

      return Right(
        SyncReport(
          appId: app.id,
          rootPath: rootPath,
          scannedAt: DateTime.now(),
          diff: EntryDiffer.diff(
            base: base,
            incoming: diskEntries,
            local: local,
            languages: synced,
          ),
          diskEntries: diskEntries,
          syncedLanguages: synced,
          newLanguages: (onDisk.difference(tracked).toList())..sort(),
          missingLanguages: (tracked.difference(onDisk).toList())..sort(),
          skipped: project.skipped,
          isFirstSync: isFirstSync,
        ),
      );
    } on CacheException catch (e) {
      return Left(CacheFailure(message: e.message));
    } on Exception catch (e) {
      return Left(CacheFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, int>> applyChanges(
    SyncReport report,
    Map<String, ChangeDirection> directions,
  ) async {
    try {
      // Re-read rather than trusting the copy taken at check time: the
      // editor may have been used since, and cells outside this diff must
      // survive untouched.
      final local = await translationLocalDataSource.getEntries(report.appId);
      final merged = EntryDiffer.apply(
        local: local,
        changes: report.diff.changes,
        directions: directions,
      );
      await translationLocalDataSource.saveEntries(report.appId, merged);

      await _writeBaseline(
        appId: report.appId,
        diskEntries: report.diskEntries,
        languages: report.syncedLanguages,
        rootPath: report.rootPath,
      );

      final applied = report.diff.changes
          .where(
            (change) =>
                (directions[change.id] ?? change.defaultDirection) ==
                ChangeDirection.takeIncoming,
          )
          .length;
      return Right(applied);
    } on CacheException catch (e) {
      return Left(CacheFailure(message: e.message));
    } on Exception catch (e) {
      return Left(CacheFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> recordBaseline({
    required String appId,
    required EntryMap diskEntries,
    required Set<String> languages,
    required String rootPath,
  }) async {
    try {
      await _writeBaseline(
        appId: appId,
        diskEntries: diskEntries,
        languages: languages,
        rootPath: rootPath,
      );
      return const Right(null);
    } on CacheException catch (e) {
      return Left(CacheFailure(message: e.message));
    } on Exception catch (e) {
      return Left(CacheFailure(message: e.toString()));
    }
  }

  /// Reads the stored baseline, treating a corrupt one as absent.
  ///
  /// [EntrySnapshotStoreImpl.read] already clears the bad value before
  /// throwing, so falling back to a first sync recovers on its own.
  Future<EntrySnapshot?> _readSnapshot(String appId) async {
    try {
      return await snapshotStore.read(appId, SnapshotSource.disk);
    } on CacheException {
      return null;
    }
  }

  Future<void> _writeBaseline({
    required String appId,
    required EntryMap diskEntries,
    required Set<String> languages,
    required String rootPath,
  }) async {
    final previous = await _readSnapshot(appId);
    await snapshotStore.write(
      appId,
      SnapshotSource.disk,
      EntrySnapshot(
        entries: EntryDiffer.nextBaseline(
          previous: previous?.entries ?? const {},
          incoming: diskEntries,
          languages: languages,
        ),
        syncedAt: DateTime.now(),
        origin: rootPath,
      ),
    );
  }
}
