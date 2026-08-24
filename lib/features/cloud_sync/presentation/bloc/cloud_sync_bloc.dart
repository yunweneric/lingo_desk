import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/firebase/cloud_availability.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/preferences/auth_controller.dart';
import '../../../../core/usecases/usecase.dart';
import '../../../app_management/domain/usecases/get_app_overviews.dart';
import '../../domain/usecases/cloud_usecases.dart';
import 'cloud_sync_event.dart';
import 'cloud_sync_state.dart';

/// Drives the cloud workspace page.
///
/// Every write is user-initiated: there is no timer, no listener and no
/// push on save. That is the roadmap's second constraint expressed in code
/// — nothing leaves the machine unless someone asks it to.
class CloudSyncBloc extends Bloc<CloudSyncEvent, CloudSyncState> {
  CloudSyncBloc({
    required this.listCloudApps,
    required this.pushAppToCloud,
    required this.prepareCloudPull,
    required this.applyCloudPull,
    required this.pullNewCloudApp,
    required this.deleteCloudApp,
    required this.getAppOverviews,
    required this.authController,
  }) : super(const CloudSyncState()) {
    on<LoadCloudWorkspaceEvent>(_onLoad);
    on<PushAppEvent>(_onPush);
    on<PreparePullEvent>(_onPreparePull);
    on<PullDirectionSetEvent>(_onPullDirection);
    on<AllPullDirectionsSetEvent>(_onAllPullDirections);
    on<ApplyPullEvent>(_onApplyPull);
    on<CancelPullEvent>(_onCancelPull);
    on<PullNewAppEvent>(_onPullNew);
    on<DeleteCloudAppEvent>(_onDelete);
  }

  final ListCloudApps listCloudApps;
  final PushAppToCloud pushAppToCloud;
  final PrepareCloudPull prepareCloudPull;
  final ApplyCloudPull applyCloudPull;
  final PullNewCloudApp pullNewCloudApp;
  final DeleteCloudApp deleteCloudApp;
  final GetAppOverviews getAppOverviews;
  final AuthController authController;

  Future<void> _onLoad(
    LoadCloudWorkspaceEvent event,
    Emitter<CloudSyncState> emit,
  ) async {
    final available = CloudAvailability.isEnabled;
    final signedIn = authController.isSignedIn;

    emit(
      state.copyWith(
        isLoading: available && signedIn,
        isAvailable: available,
        isSignedIn: signedIn,
      ),
    );

    if (!available || !signedIn) {
      return;
    }

    final overviews = await getAppOverviews(const NoParams());
    final locals = overviews.getOrElse(() => []).map((o) => o.app).toList();

    final result = await listCloudApps(const NoParams());
    emit(
      result.fold(
        (failure) => state.copyWith(
          isLoading: false,
          localApps: locals,
          notice: CloudNotice(failure.message, isError: true),
        ),
        (apps) => state.copyWith(
          isLoading: false,
          localApps: locals,
          cloudApps: apps,
        ),
      ),
    );
  }

  Future<void> _onPush(PushAppEvent event, Emitter<CloudSyncState> emit) async {
    emit(state.copyWith(busyAppId: event.app.id));
    final result = await pushAppToCloud(event.app);

    final failure = result.fold((failure) => failure, (_) => null);
    if (failure != null) {
      emit(
        state.copyWith(
          clearBusy: true,
          notice: CloudNotice(failure.message, isError: true),
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        clearBusy: true,
        notice: CloudNotice(
          LocaleKeys.cloudPushedToast.tr(namedArgs: {'name': event.app.name}),
        ),
      ),
    );
    add(LoadCloudWorkspaceEvent());
  }

  Future<void> _onPreparePull(
    PreparePullEvent event,
    Emitter<CloudSyncState> emit,
  ) async {
    emit(state.copyWith(busyAppId: event.appId));
    final result = await prepareCloudPull(event.appId);

    emit(
      result.fold(
        (failure) => state.copyWith(
          clearBusy: true,
          notice: CloudNotice(failure.message, isError: true),
        ),
        (report) => report.hasChanges
            ? state.copyWith(
                clearBusy: true,
                pull: report,
                pullDirections: report.diff.defaultDirections,
                pullDecided: const {},
              )
            // Nothing to review is worth saying out loud; opening an empty
            // sheet would make the user work out that it was empty.
            : state.copyWith(
                clearBusy: true,
                notice: CloudNotice(LocaleKeys.cloudUpToDate.tr()),
              ),
      ),
    );
  }

  void _onPullDirection(
    PullDirectionSetEvent event,
    Emitter<CloudSyncState> emit,
  ) {
    if (state.pull == null) {
      return;
    }
    emit(
      state.copyWith(
        pullDirections: {
          ...state.pullDirections,
          event.changeId: event.direction,
        },
        pullDecided: {...state.pullDecided, event.changeId},
      ),
    );
  }

  void _onAllPullDirections(
    AllPullDirectionsSetEvent event,
    Emitter<CloudSyncState> emit,
  ) {
    final report = state.pull;
    if (report == null) {
      return;
    }
    final ids = report.diff.changes.map((change) => change.id).toList();
    emit(
      state.copyWith(
        pullDirections: {
          ...state.pullDirections,
          for (final id in ids) id: event.direction,
        },
        pullDecided: {...state.pullDecided, ...ids},
      ),
    );
  }

  Future<void> _onApplyPull(
    ApplyPullEvent event,
    Emitter<CloudSyncState> emit,
  ) async {
    final report = state.pull;
    if (report == null || state.isApplyingPull) {
      return;
    }

    emit(state.copyWith(isApplyingPull: true));
    final result = await applyCloudPull(
      ApplyCloudPullParams(report: report, directions: state.pullDirections),
    );

    emit(
      result.fold(
        (failure) => state.copyWith(
          isApplyingPull: false,
          notice: CloudNotice(failure.message, isError: true),
        ),
        (applied) => state.copyWith(
          isApplyingPull: false,
          clearPull: true,
          notice: CloudNotice(
            applied == 0
                ? LocaleKeys.cloudPulledNoneToast.tr()
                : LocaleKeys.cloudPulledToast.tr(
                    namedArgs: {'count': '$applied'},
                  ),
          ),
        ),
      ),
    );
  }

  void _onCancelPull(CancelPullEvent event, Emitter<CloudSyncState> emit) {
    emit(state.copyWith(clearPull: true));
  }

  Future<void> _onPullNew(
    PullNewAppEvent event,
    Emitter<CloudSyncState> emit,
  ) async {
    emit(state.copyWith(busyAppId: event.appId));
    final result = await pullNewCloudApp(event.appId);

    final failure = result.fold((failure) => failure, (_) => null);
    if (failure != null) {
      emit(
        state.copyWith(
          clearBusy: true,
          notice: CloudNotice(failure.message, isError: true),
        ),
      );
      return;
    }

    emit(state.copyWith(clearBusy: true));
    add(LoadCloudWorkspaceEvent());
  }

  Future<void> _onDelete(
    DeleteCloudAppEvent event,
    Emitter<CloudSyncState> emit,
  ) async {
    final name = state.cloudApps
        .where((app) => app.id == event.appId)
        .map((app) => app.name)
        .firstOrNull;

    emit(state.copyWith(busyAppId: event.appId));
    final result = await deleteCloudApp(event.appId);

    final failure = result.fold((failure) => failure, (_) => null);
    if (failure != null) {
      emit(
        state.copyWith(
          clearBusy: true,
          notice: CloudNotice(failure.message, isError: true),
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        clearBusy: true,
        notice: CloudNotice(
          LocaleKeys.cloudDeletedToast.tr(namedArgs: {'name': name ?? ''}),
        ),
      ),
    );
    add(LoadCloudWorkspaceEvent());
  }
}
