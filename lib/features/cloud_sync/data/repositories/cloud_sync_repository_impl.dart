import 'package:dartz/dartz.dart';

import '../../../../core/errors/exceptions.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/sync/export.dart';
import '../../../app_management/domain/entities/app.dart';
import '../../../app_management/domain/repositories/app_repository.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../../../translation_editor/data/datasources/translation_local_data_source.dart';
import '../../domain/entities/cloud_app.dart';
import '../../domain/entities/cloud_pull.dart';
import '../../domain/repositories/cloud_sync_repository.dart';
import '../datasources/cloud_remote_data_source.dart';

class CloudSyncRepositoryImpl implements CloudSyncRepository {
  const CloudSyncRepositoryImpl({
    required this.remoteDataSource,
    required this.authRepository,
    required this.appRepository,
    required this.translationLocalDataSource,
    required this.snapshotStore,
  });

  final CloudRemoteDataSource remoteDataSource;
  final AuthRepository authRepository;
  final AppRepository appRepository;
  final TranslationLocalDataSource translationLocalDataSource;
  final EntrySnapshotStore snapshotStore;

  @override
  Future<Either<Failure, List<CloudApp>>> listApps() =>
      _withSession((token, uid) => remoteDataSource.listApps(token, uid));

  @override
  Future<Either<Failure, CloudApp>> pushApp(App app) {
    return _withSession((token, uid) async {
      final entries = await translationLocalDataSource.getEntries(app.id);
      final cloudApp = CloudApp(
        id: app.id,
        name: app.name,
        sourceLanguage: app.sourceLanguage,
        targetLanguages: app.targetLanguages,
        createdAt: app.createdAt,
        updatedAt: app.updatedAt,
        pushedAt: DateTime.now(),
        keyCount: entries.length,
        iconImage: app.iconImage,
      );

      final pushed = await remoteDataSource.putApp(
        token,
        uid,
        cloudApp,
        entries,
      );

      // Both sides now hold the same thing, which is exactly when the
      // baseline should move. Skipping this would make the next pull
      // report everything just pushed as an incoming change.
      await _writeBaseline(
        appId: app.id,
        entries: entries,
        languages: app.allLanguages.toSet(),
        uid: uid,
      );

      return pushed;
    });
  }

  @override
  Future<Either<Failure, CloudPullReport>> preparePull(String appId) {
    return _withSession((token, uid) async {
      final cloudApp = await remoteDataSource.getApp(token, uid, appId);
      if (cloudApp == null) {
        throw CloudException(LocaleKeys.errorsCloudNotFound.tr());
      }

      final cloudEntries = await remoteDataSource.getEntries(token, uid, appId);
      final local = await translationLocalDataSource.getEntries(appId);
      final snapshot = await _readSnapshot(appId);

      // Only the languages the cloud copy actually carries are compared;
      // a locale this machine added and never pushed is left alone rather
      // than read as deleted there.
      final languages = <String>{
        for (final entry in cloudEntries.values) ...entry.keys,
      };

      return CloudPullReport(
        app: cloudApp,
        diff: EntryDiffer.diff(
          // No baseline means this machine has never exchanged with the
          // workspace. Seeding from local keeps the first pull to a review
          // rather than an overwrite.
          base: snapshot?.entries ?? local,
          incoming: cloudEntries,
          local: local,
          languages: languages,
        ),
        cloudEntries: cloudEntries,
        languages: languages,
        isFirstPull: snapshot == null,
      );
    });
  }

  @override
  Future<Either<Failure, int>> applyPull(
    CloudPullReport report,
    Map<String, ChangeDirection> directions,
  ) {
    return _withSession((token, uid) async {
      final appId = report.app.id;
      // Re-read so edits made while the review was open survive.
      final local = await translationLocalDataSource.getEntries(appId);
      final merged = EntryDiffer.apply(
        local: local,
        changes: report.diff.changes,
        directions: directions,
      );
      await translationLocalDataSource.saveEntries(appId, merged);

      await _writeBaseline(
        appId: appId,
        entries: report.cloudEntries,
        languages: report.languages,
        uid: uid,
      );

      return report.diff.changes
          .where(
            (change) =>
                (directions[change.id] ?? change.defaultDirection) ==
                ChangeDirection.takeIncoming,
          )
          .length;
    });
  }

  @override
  Future<Either<Failure, App>> pullNewApp(String appId) {
    return _withSession((token, uid) async {
      final cloudApp = await remoteDataSource.getApp(token, uid, appId);
      if (cloudApp == null) {
        throw CloudException(LocaleKeys.errorsCloudNotFound.tr());
      }

      final entries = await remoteDataSource.getEntries(token, uid, appId);

      // The cloud id is reused so both machines keep calling it the same
      // app and a later push updates that document instead of forking it.
      // If it is already here, creating a second copy would be a silent
      // duplicate — the reviewed pull is the right tool for that, and
      // saying so is better than guessing.
      final existing = await appRepository.getAppById(appId);
      if (existing.isRight()) {
        throw CloudException(LocaleKeys.errorsCloudAlreadyLocal.tr());
      }

      final created = await appRepository.createApp(
        App(
          id: appId,
          name: cloudApp.name,
          sourceLanguage: cloudApp.sourceLanguage,
          targetLanguages: cloudApp.targetLanguages,
          createdAt: cloudApp.createdAt,
          updatedAt: DateTime.now(),
          iconImage: cloudApp.iconImage,
          // Deliberately no projectPath: paths belong to the machine that
          // made them. Importing the folder here relinks it.
        ),
      );

      return created.fold<Future<App>>(
        (failure) async => throw CloudException(failure.message),
        (app) async {
          await translationLocalDataSource.saveEntries(app.id, entries);
          await _writeBaseline(
            appId: app.id,
            entries: entries,
            languages: cloudApp.allLanguages.toSet(),
            uid: uid,
          );
          return app;
        },
      );
    });
  }

  @override
  Future<Either<Failure, void>> deleteApp(String appId) {
    return _withSession((token, uid) async {
      await remoteDataSource.deleteApp(token, uid, appId);
      // The local app keeps working; only the shared copy is gone, so the
      // baseline that described it goes too.
      await snapshotStore.clear(appId, SnapshotSource.cloud);
    });
  }

  /// Runs [action] with the signed-in user's id and a valid id token, or
  /// fails cleanly.
  ///
  /// The token is resolved per operation rather than held, so a long editing
  /// session cannot carry an expired one into a push — the auth layer
  /// refreshes it here when it is close to expiring.
  Future<Either<Failure, T>> _withSession<T>(
    Future<T> Function(String idToken, String uid) action,
  ) async {
    final uid = authRepository.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      return Left(CloudFailure(message: LocaleKeys.errorsCloudSignedOut.tr()));
    }

    final String? idToken;
    try {
      idToken = await authRepository.idToken();
    } on Exception {
      return Left(
        CloudFailure(message: LocaleKeys.errorsAuthSessionExpired.tr()),
      );
    }
    if (idToken == null || idToken.isEmpty) {
      return Left(
        CloudFailure(message: LocaleKeys.errorsAuthSessionExpired.tr()),
      );
    }

    try {
      return Right(await action(idToken, uid));
    } on CloudException catch (e) {
      return Left(CloudFailure(message: e.message));
    } on CacheException catch (e) {
      return Left(CacheFailure(message: e.message));
    } on Exception catch (e) {
      return Left(CloudFailure(message: e.toString()));
    }
  }

  Future<EntrySnapshot?> _readSnapshot(String appId) async {
    try {
      return await snapshotStore.read(appId, SnapshotSource.cloud);
    } on CacheException {
      return null;
    }
  }

  Future<void> _writeBaseline({
    required String appId,
    required EntryMap entries,
    required Set<String> languages,
    required String uid,
  }) async {
    final previous = await _readSnapshot(appId);
    await snapshotStore.write(
      appId,
      SnapshotSource.cloud,
      EntrySnapshot(
        entries: EntryDiffer.nextBaseline(
          previous: previous?.entries ?? const {},
          incoming: entries,
          languages: languages,
        ),
        syncedAt: DateTime.now(),
        origin: uid,
      ),
    );
  }
}
