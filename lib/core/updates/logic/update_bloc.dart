import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../update_service.dart';
import 'update_event.dart';
import 'update_state.dart';

export 'update_event.dart';
export 'update_state.dart';

/// Drives the update check, the download and the handoff to the installer.
///
/// Lives above the router rather than inside the Updates pane: the check
/// runs at launch whether or not anyone opens Settings, and the toast that
/// announces a new version is the app shell's. One instance, two readers.
class UpdateBloc extends Bloc<UpdateEvent, UpdateState> {
  UpdateBloc(this._service) : super(const UpdateState()) {
    on<CheckForUpdates>(_onCheck);
    on<DownloadUpdate>(_onDownload);
    on<CancelDownload>(_onCancel);
    on<InstallUpdate>(_onInstall);
    on<SkipThisVersion>(_onSkip);
    on<RevealDownload>(_onReveal);
    on<SetAutomaticChecks>(_onSetAutomaticChecks);
    on<UpdateProgressed>(_onProgress);
    on<UpdateBootstrapped>(_onBootstrapped);

    // Six hours rather than twenty-four. The service enforces the real
    // daily interval; checking more often than that just means a machine
    // that was asleep at its slot picks it up within a few hours of
    // waking, instead of waiting for the next full day.
    _timer = Timer.periodic(
      const Duration(hours: 6),
      (_) => add(const CheckForUpdates()),
    );

    unawaited(_bootstrap());
  }

  final UpdateService _service;
  late final Timer _timer;

  Future<void> _bootstrap() async {
    // Everything here is a question the platform answers, and an app that
    // cannot read its own version should still be usable. The state simply
    // keeps its empty defaults, and the version line hides itself.
    final String version;
    final bool writable;
    try {
      version = await _service.currentVersion();
      writable = await _service.canInstallInPlace();
    } on Exception {
      return;
    }
    if (isClosed) {
      return;
    }
    add(
      UpdateBootstrapped(
        currentVersion: version,
        canInstallInPlace: writable,
        automaticChecks: _service.automaticChecks,
        lastCheckedAt: _service.lastCheckedAt,
      ),
    );
  }

  void _onBootstrapped(UpdateBootstrapped event, Emitter<UpdateState> emit) {
    emit(
      state.copyWith(
        currentVersion: event.currentVersion,
        canInstallInPlace: event.canInstallInPlace,
        automaticChecks: event.automaticChecks,
        lastCheckedAt: event.lastCheckedAt,
      ),
    );
  }

  Future<void> _onCheck(
    CheckForUpdates event,
    Emitter<UpdateState> emit,
  ) async {
    // A download or an install in flight outranks a timer waking up.
    if (state.isBusy || state.status == UpdateStatus.readyToInstall) {
      return;
    }

    emit(
      state.copyWith(
        status: UpdateStatus.checking,
        clearError: true,
        clearSavedPath: true,
      ),
    );
    final result = await _service.check(manual: event.manual);
    if (isClosed) {
      return;
    }

    final checkedAt = _service.lastCheckedAt;
    switch (result.outcome) {
      case UpdateCheckOutcome.available:
        final release = result.release!;
        // A skipped version stays skipped until a newer one arrives, and a
        // manual check overrides the skip — pressing the button is asking.
        if (!event.manual && _service.isSkipped(release)) {
          emit(
            state.copyWith(status: UpdateStatus.idle, lastCheckedAt: checkedAt),
          );
          return;
        }
        emit(
          state.copyWith(
            status: release.hasBuild
                ? UpdateStatus.available
                : UpdateStatus.noBuild,
            release: release,
            lastCheckedAt: checkedAt,
            receivedBytes: 0,
            totalBytes:
                release
                    .assetFor(inPlace: state.canInstallInPlace)
                    ?.sizeInBytes ??
                0,
          ),
        );
      case UpdateCheckOutcome.upToDate:
        emit(
          state.copyWith(
            status: UpdateStatus.upToDate,
            release: result.release,
            lastCheckedAt: checkedAt,
          ),
        );
      case UpdateCheckOutcome.skipped:
        emit(
          state.copyWith(status: UpdateStatus.idle, lastCheckedAt: checkedAt),
        );
      case UpdateCheckOutcome.unreachable:
        // Only a check someone asked for reports a failure. A background
        // check that could not reach GitHub is not news.
        emit(
          event.manual
              ? state.copyWith(
                  status: UpdateStatus.failed,
                  checkFailure: result.failure,
                  lastCheckedAt: checkedAt,
                )
              : state.copyWith(
                  status: UpdateStatus.idle,
                  lastCheckedAt: checkedAt,
                ),
        );
    }
  }

  Future<void> _onDownload(
    DownloadUpdate event,
    Emitter<UpdateState> emit,
  ) async {
    final release = state.release;
    if (release == null || state.isBusy) {
      return;
    }
    final asset = release.assetFor(inPlace: state.canInstallInPlace);
    if (asset == null) {
      return;
    }

    emit(
      state.copyWith(
        status: UpdateStatus.downloading,
        receivedBytes: 0,
        totalBytes: asset.sizeInBytes,
        clearError: true,
        clearSavedPath: true,
      ),
    );

    // A 40 MB download arrives in thousands of chunks; an event per chunk
    // is a queue nobody can see the end of, so only whole percents — and
    // the last byte, so the bar always reaches its end — become events.
    var reported = 0;

    final DownloadedUpdate downloaded;
    try {
      downloaded = await _service.download(
        release,
        onProgress: (received, total) {
          if (isClosed) {
            return;
          }
          if (total > 0 && received < total) {
            if ((received - reported) / total < 0.01) {
              return;
            }
          }
          reported = received;
          add(UpdateProgressed(received, total));
        },
      );
    } on UpdateDownloadException catch (e) {
      if (isClosed) {
        return;
      }
      // Cancelling lands here too, and a cancel is not a failure — the
      // state it should leave behind is the offer to try again.
      emit(
        e.reason == 'cancelled'
            ? state.copyWith(
                status: UpdateStatus.available,
                receivedBytes: 0,
              )
            : state.copyWith(
                status: UpdateStatus.failed,
                errorCode: 'download_failed',
              ),
      );
      return;
    }
    if (isClosed) {
      return;
    }

    // A build meant to be run by hand is finished the moment it is on
    // disk. Only the swappable archive goes on to be checked.
    if (!downloaded.installable) {
      emit(
        state.copyWith(
          status: UpdateStatus.downloaded,
          savedPath: downloaded.path,
        ),
      );
      return;
    }

    emit(state.copyWith(status: UpdateStatus.verifying));
    final prepared = await _service.prepare(release);
    if (isClosed) {
      return;
    }

    if (!prepared.ok) {
      emit(
        state.copyWith(
          status: UpdateStatus.failed,
          errorCode: prepared.code ?? 'prepare_failed',
          canRetryManually: prepared.canRetryManually,
        ),
      );
      await _service.discard();
      return;
    }

    emit(state.copyWith(status: UpdateStatus.readyToInstall));
  }

  void _onProgress(UpdateProgressed event, Emitter<UpdateState> emit) {
    if (state.status != UpdateStatus.downloading) {
      return;
    }
    emit(
      state.copyWith(
        receivedBytes: event.received,
        totalBytes: event.total > 0 ? event.total : state.totalBytes,
      ),
    );
  }

  Future<void> _onCancel(
    CancelDownload event,
    Emitter<UpdateState> emit,
  ) async {
    if (state.status != UpdateStatus.downloading) {
      return;
    }
    _service.cancelDownload();
    emit(state.copyWith(status: UpdateStatus.available, receivedBytes: 0));
  }

  Future<void> _onInstall(
    InstallUpdate event,
    Emitter<UpdateState> emit,
  ) async {
    if (state.status != UpdateStatus.readyToInstall) {
      return;
    }

    emit(state.copyWith(status: UpdateStatus.installing, clearError: true));
    final result = await _service.install();

    // Reaching here with a success at all is only possible in the moment
    // before the app is torn down; anything else did not work.
    if (isClosed || result.ok) {
      return;
    }
    emit(
      state.copyWith(
        status: UpdateStatus.failed,
        errorCode: result.code ?? 'install_failed',
        canRetryManually: result.canRetryManually,
      ),
    );
  }

  Future<void> _onSkip(SkipThisVersion event, Emitter<UpdateState> emit) async {
    final release = state.release;
    if (release == null) {
      return;
    }
    emit(state.copyWith(status: UpdateStatus.idle, clearError: true));
    await _service.skip(release);
  }

  Future<void> _onReveal(
    RevealDownload event,
    Emitter<UpdateState> emit,
  ) async {
    final path = state.savedPath;
    if (path == null) {
      return;
    }
    try {
      await _service.reveal(path);
    } on Exception {
      // The file is on disk either way; a file manager that refuses to
      // open is not worth an error state.
    }
  }

  Future<void> _onSetAutomaticChecks(
    SetAutomaticChecks event,
    Emitter<UpdateState> emit,
  ) async {
    emit(state.copyWith(automaticChecks: event.enabled));
    await _service.setAutomaticChecks(event.enabled);
  }

  @override
  Future<void> close() async {
    _timer.cancel();
    _service.cancelDownload();
    return super.close();
  }
}
