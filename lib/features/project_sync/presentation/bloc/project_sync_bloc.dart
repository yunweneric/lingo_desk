import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/sync/export.dart';
import '../../../app_management/domain/entities/app.dart';
import '../../../app_management/domain/usecases/get_app_by_id.dart';
import '../../../app_management/domain/usecases/update_app.dart';
import '../../domain/usecases/apply_project_sync.dart';
import '../../domain/usecases/check_project_changes.dart';
import 'project_sync_event.dart';
import 'project_sync_state.dart';

/// Drives the review sheet: scan, let the user rule on each difference,
/// then write the accepted ones.
///
/// Nothing reaches storage until [ApplyProjectSyncEvent] — every other
/// event only moves the selection around.
class ProjectSyncBloc extends Bloc<ProjectSyncEvent, ProjectSyncState> {
  ProjectSyncBloc({
    required this.getAppById,
    required this.checkProjectChanges,
    required this.applyProjectSync,
    required this.updateApp,
  }) : super(ProjectSyncInitial()) {
    on<LoadProjectSyncEvent>(_onLoad);
    on<RefreshProjectSyncEvent>(_onRefresh);
    on<ChangeDirectionSetEvent>(_onChangeDirection);
    on<KeyDirectionSetEvent>(_onKeyDirection);
    on<AllDirectionsSetEvent>(_onAllDirections);
    on<ApplyProjectSyncEvent>(_onApply);
    on<AdoptNewLanguagesEvent>(_onAdoptLanguages);
  }

  final GetAppById getAppById;
  final CheckProjectChanges checkProjectChanges;
  final ApplyProjectSync applyProjectSync;
  final UpdateApp updateApp;

  Future<void> _onLoad(
    LoadProjectSyncEvent event,
    Emitter<ProjectSyncState> emit,
  ) async {
    emit(ProjectSyncScanning());

    final appResult = await getAppById(GetAppByIdParams(id: event.appId));
    await appResult.fold(
      (failure) async => emit(ProjectSyncFailed(message: failure.message)),
      (app) => _scan(app, emit),
    );
  }

  Future<void> _onRefresh(
    RefreshProjectSyncEvent event,
    Emitter<ProjectSyncState> emit,
  ) async {
    final app = _currentApp;
    if (app == null) {
      return;
    }
    emit(ProjectSyncScanning(app: app));
    await _scan(app, emit);
  }

  /// Walks the folder and puts the report on screen with its default
  /// directions selected.
  Future<void> _scan(App app, Emitter<ProjectSyncState> emit) async {
    final result = await checkProjectChanges(app);
    result.fold(
      (failure) => emit(ProjectSyncFailed(message: failure.message, app: app)),
      (report) => emit(
        ProjectSyncReady(
          app: app,
          report: report,
          directions: report.diff.defaultDirections,
        ),
      ),
    );
  }

  void _onChangeDirection(
    ChangeDirectionSetEvent event,
    Emitter<ProjectSyncState> emit,
  ) {
    final state = _ready;
    if (state == null) {
      return;
    }
    emit(
      state.copyWith(
        directions: {...state.directions, event.changeId: event.direction},
        decided: {...state.decided, event.changeId},
        clearError: true,
      ),
    );
  }

  void _onKeyDirection(
    KeyDirectionSetEvent event,
    Emitter<ProjectSyncState> emit,
  ) {
    final state = _ready;
    if (state == null) {
      return;
    }
    final ids = state.report.diff.changes
        .where((change) => change.key == event.key)
        .map((change) => change.id);
    _setMany(state, ids, event.direction, emit);
  }

  void _onAllDirections(
    AllDirectionsSetEvent event,
    Emitter<ProjectSyncState> emit,
  ) {
    final state = _ready;
    if (state == null) {
      return;
    }
    _setMany(
      state,
      state.report.diff.changes.map((change) => change.id),
      event.direction,
      emit,
    );
  }

  void _setMany(
    ProjectSyncReady state,
    Iterable<String> ids,
    ChangeDirection direction,
    Emitter<ProjectSyncState> emit,
  ) {
    final idList = ids.toList();
    emit(
      state.copyWith(
        directions: {
          ...state.directions,
          for (final id in idList) id: direction,
        },
        decided: {...state.decided, ...idList},
        clearError: true,
      ),
    );
  }

  Future<void> _onApply(
    ApplyProjectSyncEvent event,
    Emitter<ProjectSyncState> emit,
  ) async {
    final state = _ready;
    if (state == null || state.isApplying) {
      return;
    }

    emit(state.copyWith(isApplying: true, clearError: true));

    final result = await applyProjectSync(
      ApplyProjectSyncParams(
        report: state.report,
        directions: state.directions,
      ),
    );

    result.fold(
      (failure) => emit(
        state.copyWith(isApplying: false, errorMessage: failure.message),
      ),
      (applied) =>
          emit(ProjectSyncApplied(app: state.app, appliedCount: applied)),
    );
  }

  /// Adds locales that exist on disk to the app's targets, then re-scans
  /// so their keys are compared on the next pass.
  ///
  /// Two steps rather than one: the languages an app tracks are its own
  /// setting, and widening it should look the same here as it does in app
  /// settings.
  Future<void> _onAdoptLanguages(
    AdoptNewLanguagesEvent event,
    Emitter<ProjectSyncState> emit,
  ) async {
    final state = _ready;
    if (state == null || event.languages.isEmpty) {
      return;
    }

    final app = state.app;
    final targets = {...app.targetLanguages, ...event.languages}
      ..remove(app.sourceLanguage);

    emit(ProjectSyncScanning(app: app));

    final result = await updateApp(
      UpdateAppParams(
        app: App(
          id: app.id,
          name: app.name,
          sourceLanguage: app.sourceLanguage,
          targetLanguages: targets.toList()..sort(),
          createdAt: app.createdAt,
          updatedAt: app.updatedAt,
          iconImage: app.iconImage,
          projectPath: app.projectPath,
          languageFiles: app.languageFiles,
        ),
      ),
    );

    await result.fold(
      (failure) async =>
          emit(ProjectSyncFailed(message: failure.message, app: app)),
      (updated) => _scan(updated, emit),
    );
  }

  ProjectSyncReady? get _ready {
    final current = state;
    return current is ProjectSyncReady ? current : null;
  }

  App? get _currentApp {
    return switch (state) {
      ProjectSyncReady(:final app) => app,
      ProjectSyncScanning(:final app) => app,
      ProjectSyncFailed(:final app) => app,
      _ => null,
    };
  }
}
