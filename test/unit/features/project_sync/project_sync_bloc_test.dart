import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_desk/core/errors/failures.dart';
import 'package:lingo_desk/core/localization/export.dart';
import 'package:lingo_desk/core/sync/entry_change.dart';
import 'package:lingo_desk/core/sync/entry_differ.dart';
import 'package:lingo_desk/features/app_management/domain/entities/app.dart';
import 'package:lingo_desk/features/app_management/domain/entities/app_overview.dart';
import 'package:lingo_desk/features/app_management/domain/repositories/app_repository.dart';
import 'package:lingo_desk/features/app_management/domain/usecases/get_app_by_id.dart';
import 'package:lingo_desk/features/app_management/domain/usecases/update_app.dart';
import 'package:lingo_desk/features/project_sync/domain/entities/sync_report.dart';
import 'package:lingo_desk/features/project_sync/domain/repositories/project_sync_repository.dart';
import 'package:lingo_desk/features/project_sync/domain/usecases/apply_project_sync.dart';
import 'package:lingo_desk/features/project_sync/domain/usecases/check_project_changes.dart';
import 'package:lingo_desk/features/project_sync/presentation/bloc/project_sync_bloc.dart';
import 'package:lingo_desk/features/project_sync/presentation/bloc/project_sync_event.dart';
import 'package:lingo_desk/features/project_sync/presentation/bloc/project_sync_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Drives the whole sync flow through the real use cases, with only the two
/// repositories faked. Mocking the use cases instead would have tested the
/// bloc against a mirror of itself.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // easy_localization reads its saved locale from preferences, so the
    // in-memory store has to exist before it is initialised.
    SharedPreferences.setMockInitialValues({});
    await AppLocalization.ensureInitialized();
  });

  final app = App(
    id: 'app-1',
    name: 'Portal',
    sourceLanguage: 'en',
    targetLanguages: const ['fr'],
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
    projectPath: '/tmp/portal',
  );

  /// One clean change and one conflict — enough to exercise both the
  /// default-direction split and the undecided-conflict count.
  SyncReport reportFor(App forApp) {
    final base = {
      'a': {'en': 'A'},
      'b': {'en': 'B'},
    };
    final disk = {
      'a': {'en': 'DISK'},
      'b': {'en': 'B2'},
    };
    final local = {
      'a': {'en': 'MINE'},
      'b': {'en': 'B'},
    };

    return SyncReport(
      appId: forApp.id,
      rootPath: '/tmp/portal',
      scannedAt: DateTime(2026),
      diff: EntryDiffer.diff(
        base: base,
        incoming: disk,
        local: local,
        languages: {'en'},
      ),
      diskEntries: disk,
      syncedLanguages: const {'en'},
      newLanguages: const ['de'],
      missingLanguages: const [],
      skipped: const [],
      isFirstSync: false,
    );
  }

  late _FakeAppRepository apps;
  late _FakeProjectSyncRepository sync;

  setUp(() {
    apps = _FakeAppRepository(app);
    sync = _FakeProjectSyncRepository(reportFor);
  });

  ProjectSyncBloc build() => ProjectSyncBloc(
    getAppById: GetAppById(apps),
    checkProjectChanges: CheckProjectChanges(sync),
    applyProjectSync: ApplyProjectSync(sync),
    updateApp: UpdateApp(apps),
  );

  ProjectSyncReady readyOf(ProjectSyncBloc bloc) =>
      bloc.state as ProjectSyncReady;

  group('loading', () {
    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'scans and lands on a report',
      build: build,
      act: (bloc) => bloc.add(LoadProjectSyncEvent('app-1')),
      expect: () => [isA<ProjectSyncScanning>(), isA<ProjectSyncReady>()],
      verify: (bloc) {
        final state = readyOf(bloc);
        expect(state.report.diff.changes, hasLength(2));
        expect(state.report.diff.conflicts, hasLength(1));
      },
    );

    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'conflicts start undecided, and start held back',
      build: build,
      act: (bloc) => bloc.add(LoadProjectSyncEvent('app-1')),
      verify: (bloc) {
        final state = readyOf(bloc);
        // One conflict, waiting on the user; one clean change ready to take.
        expect(state.undecidedConflicts, 1);
        expect(state.incomingCount, 1);
      },
    );

    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'a missing app fails without a report',
      build: () {
        apps.failure = const CacheFailure(message: 'gone');
        return build();
      },
      act: (bloc) => bloc.add(LoadProjectSyncEvent('nope')),
      expect: () => [isA<ProjectSyncScanning>(), isA<ProjectSyncFailed>()],
      verify: (bloc) =>
          expect((bloc.state as ProjectSyncFailed).message, 'gone'),
    );

    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'a failed scan keeps the app so the page can still name it',
      build: () {
        sync.checkFailure = const FileFailure(message: 'folder gone');
        return build();
      },
      act: (bloc) => bloc.add(LoadProjectSyncEvent('app-1')),
      expect: () => [isA<ProjectSyncScanning>(), isA<ProjectSyncFailed>()],
      verify: (bloc) {
        final state = bloc.state as ProjectSyncFailed;
        expect(state.message, 'folder gone');
        expect(state.app?.id, 'app-1');
      },
    );
  });

  group('choosing directions', () {
    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'setting one direction marks only that change decided',
      build: build,
      act: (bloc) async {
        bloc.add(LoadProjectSyncEvent('app-1'));
        await Future<void>.delayed(Duration.zero);
        final conflict = readyOf(bloc).report.diff.conflicts.single;
        bloc.add(
          ChangeDirectionSetEvent(conflict.id, ChangeDirection.takeIncoming),
        );
      },
      verify: (bloc) {
        final state = readyOf(bloc);
        expect(state.undecidedConflicts, 0);
        expect(state.incomingCount, 2, reason: 'conflict now taken too');
      },
    );

    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'keeping everything local leaves nothing to write',
      build: build,
      act: (bloc) async {
        bloc.add(LoadProjectSyncEvent('app-1'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(AllDirectionsSetEvent(ChangeDirection.keepLocal));
      },
      verify: (bloc) {
        final state = readyOf(bloc);
        expect(state.incomingCount, 0);
        expect(state.undecidedConflicts, 0, reason: 'ruled on in bulk');
      },
    );

    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'a key-level choice covers every language under that key',
      build: build,
      act: (bloc) async {
        bloc.add(LoadProjectSyncEvent('app-1'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(KeyDirectionSetEvent('a', ChangeDirection.takeIncoming));
      },
      verify: (bloc) {
        final state = readyOf(bloc);
        final forA = state.report.diff.changes.where((c) => c.key == 'a');
        for (final change in forA) {
          expect(state.directions[change.id], ChangeDirection.takeIncoming);
          expect(state.isDecided(change.id), isTrue);
        }
      },
    );

    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'direction events before a scan are ignored, not a crash',
      build: build,
      act: (bloc) => bloc
        ..add(ChangeDirectionSetEvent('x', ChangeDirection.keepLocal))
        ..add(AllDirectionsSetEvent(ChangeDirection.takeIncoming))
        ..add(KeyDirectionSetEvent('a', ChangeDirection.keepLocal)),
      expect: () => <ProjectSyncState>[],
    );
  });

  group('applying', () {
    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'writes the accepted changes and reports the count',
      build: build,
      act: (bloc) async {
        bloc.add(LoadProjectSyncEvent('app-1'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(ApplyProjectSyncEvent());
      },
      verify: (bloc) {
        expect(bloc.state, isA<ProjectSyncApplied>());
        // Only the unambiguous change by default; the conflict was held.
        expect((bloc.state as ProjectSyncApplied).appliedCount, 1);
        expect(sync.appliedDirections, isNotNull);
      },
    );

    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'passes the chosen directions through, not the defaults',
      build: build,
      act: (bloc) async {
        bloc.add(LoadProjectSyncEvent('app-1'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(AllDirectionsSetEvent(ChangeDirection.takeIncoming));
        bloc.add(ApplyProjectSyncEvent());
      },
      verify: (bloc) {
        expect(
          sync.appliedDirections!.values,
          everyElement(ChangeDirection.takeIncoming),
        );
      },
    );

    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'a failed apply stays on the report with the message',
      build: () {
        sync.applyFailure = const CacheFailure(message: 'disk full');
        return build();
      },
      act: (bloc) async {
        bloc.add(LoadProjectSyncEvent('app-1'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(ApplyProjectSyncEvent());
      },
      verify: (bloc) {
        final state = readyOf(bloc);
        expect(state.errorMessage, 'disk full');
        expect(state.isApplying, isFalse, reason: 'must not stay stuck');
      },
    );

    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'applying before a scan does nothing',
      build: build,
      act: (bloc) => bloc.add(ApplyProjectSyncEvent()),
      expect: () => <ProjectSyncState>[],
    );
  });

  group('adopting new locales', () {
    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'adds them to the app and rescans',
      build: build,
      act: (bloc) async {
        bloc.add(LoadProjectSyncEvent('app-1'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(AdoptNewLanguagesEvent(const ['de']));
      },
      verify: (bloc) {
        expect(apps.updated?.targetLanguages, containsAll(['fr', 'de']));
        expect(bloc.state, isA<ProjectSyncReady>());
        expect(sync.checkCalls, 2, reason: 'rescans after widening');
      },
    );

    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'an empty list is a no-op',
      build: build,
      act: (bloc) async {
        bloc.add(LoadProjectSyncEvent('app-1'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(AdoptNewLanguagesEvent(const []));
      },
      verify: (bloc) {
        expect(apps.updated, isNull);
        expect(sync.checkCalls, 1);
      },
    );

    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'the source language is never adopted as a target',
      build: build,
      act: (bloc) async {
        bloc.add(LoadProjectSyncEvent('app-1'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(AdoptNewLanguagesEvent(const ['en', 'de']));
      },
      verify: (bloc) {
        // Assert the write happened *before* inspecting it: a null here
        // would satisfy `isNot(contains(...))` vacuously and hide the bug.
        expect(apps.updated, isNotNull, reason: 'the app must be updated');
        expect(apps.updated!.targetLanguages, isNot(contains('en')));
        expect(apps.updated!.targetLanguages, contains('de'));
        expect(bloc.state, isA<ProjectSyncReady>());
      },
    );
  });

  group('refreshing', () {
    blocTest<ProjectSyncBloc, ProjectSyncState>(
      're-runs the scan for the loaded app',
      build: build,
      act: (bloc) async {
        bloc.add(LoadProjectSyncEvent('app-1'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(RefreshProjectSyncEvent());
      },
      verify: (bloc) {
        expect(sync.checkCalls, 2);
        expect(bloc.state, isA<ProjectSyncReady>());
      },
    );

    blocTest<ProjectSyncBloc, ProjectSyncState>(
      'refreshing before anything loaded does nothing',
      build: build,
      act: (bloc) => bloc.add(RefreshProjectSyncEvent()),
      expect: () => <ProjectSyncState>[],
    );
  });
}

// ---------------------------------------------------------------------------

class _FakeAppRepository implements AppRepository {
  _FakeAppRepository(this._app);

  App _app;
  Failure? failure;

  /// The app handed to [updateApp], so a test can assert what was written.
  App? updated;

  @override
  Future<Either<Failure, App>> getAppById(String id) async =>
      failure != null ? Left(failure!) : Right(_app);

  @override
  Future<Either<Failure, App>> updateApp(App app) async {
    updated = app;
    _app = app;
    return Right(app);
  }

  @override
  Future<Either<Failure, App>> createApp(App app) async => Right(app);

  @override
  Future<Either<Failure, void>> deleteApp(String id) async => const Right(null);

  @override
  Future<Either<Failure, List<App>>> getApps() async => Right([_app]);

  @override
  Future<Either<Failure, List<AppOverview>>> getAppOverviews() async =>
      const Right([]);
}

class _FakeProjectSyncRepository implements ProjectSyncRepository {
  _FakeProjectSyncRepository(this._report);

  final SyncReport Function(App app) _report;

  Failure? checkFailure;
  Failure? applyFailure;

  int checkCalls = 0;
  Map<String, ChangeDirection>? appliedDirections;

  @override
  Future<Either<Failure, SyncReport>> checkForChanges(App app) async {
    checkCalls++;
    return checkFailure != null ? Left(checkFailure!) : Right(_report(app));
  }

  @override
  Future<Either<Failure, int>> applyChanges(
    SyncReport report,
    Map<String, ChangeDirection> directions,
  ) async {
    appliedDirections = directions;
    if (applyFailure != null) {
      return Left(applyFailure!);
    }
    final applied = report.diff.changes
        .where(
          (change) =>
              (directions[change.id] ?? change.defaultDirection) ==
              ChangeDirection.takeIncoming,
        )
        .length;
    return Right(applied);
  }

  @override
  Future<Either<Failure, void>> recordBaseline({
    required String appId,
    required EntryMap diskEntries,
    required Set<String> languages,
    required String rootPath,
  }) async => const Right(null);
}
