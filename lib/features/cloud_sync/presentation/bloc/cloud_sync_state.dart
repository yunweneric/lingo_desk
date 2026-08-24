import '../../../../core/sync/export.dart';
import '../../../app_management/domain/entities/app.dart';
import '../../domain/entities/cloud_app.dart';
import '../../domain/entities/cloud_pull.dart';

/// One toast the page should show, then forget.
class CloudNotice {
  const CloudNotice(this.message, {this.isError = false});

  final String message;
  final bool isError;
}

class CloudSyncState {
  const CloudSyncState({
    this.isLoading = false,
    this.isSignedIn = false,
    this.isAvailable = false,
    this.cloudApps = const [],
    this.localApps = const [],
    this.busyAppId,
    this.pull,
    this.pullDirections = const {},
    this.pullDecided = const {},
    this.isApplyingPull = false,
    this.notice,
  });

  final bool isLoading;
  final bool isSignedIn;

  /// Whether the platform and build support cloud at all.
  final bool isAvailable;

  final List<CloudApp> cloudApps;

  /// Local apps, so the page can say which cloud entries have a copy here
  /// and which are pull-only.
  final List<App> localApps;

  /// The app a push/pull/delete is currently running for.
  final String? busyAppId;

  /// The open review, or null when none.
  final CloudPullReport? pull;
  final Map<String, ChangeDirection> pullDirections;
  final Set<String> pullDecided;
  final bool isApplyingPull;

  final CloudNotice? notice;

  Set<String> get localAppIds => {for (final app in localApps) app.id};

  /// Workspace apps with no copy on this machine.
  List<CloudApp> get remoteOnly {
    final local = localAppIds;
    return [
      for (final app in cloudApps)
        if (!local.contains(app.id)) app,
    ];
  }

  int get pullIncomingCount {
    final report = pull;
    if (report == null) {
      return 0;
    }
    return report.diff.changes
        .where(
          (change) =>
              (pullDirections[change.id] ?? change.defaultDirection) ==
              ChangeDirection.takeIncoming,
        )
        .length;
  }

  int get undecidedConflicts {
    final report = pull;
    if (report == null) {
      return 0;
    }
    return report.diff.conflicts
        .where((change) => !pullDecided.contains(change.id))
        .length;
  }

  CloudSyncState copyWith({
    bool? isLoading,
    bool? isSignedIn,
    bool? isAvailable,
    List<CloudApp>? cloudApps,
    List<App>? localApps,
    String? busyAppId,
    CloudPullReport? pull,
    Map<String, ChangeDirection>? pullDirections,
    Set<String>? pullDecided,
    bool? isApplyingPull,
    CloudNotice? notice,
    bool clearBusy = false,
    bool clearPull = false,
    bool clearNotice = true,
  }) {
    return CloudSyncState(
      isLoading: isLoading ?? this.isLoading,
      isSignedIn: isSignedIn ?? this.isSignedIn,
      isAvailable: isAvailable ?? this.isAvailable,
      cloudApps: cloudApps ?? this.cloudApps,
      localApps: localApps ?? this.localApps,
      busyAppId: clearBusy ? null : (busyAppId ?? this.busyAppId),
      pull: clearPull ? null : (pull ?? this.pull),
      pullDirections: clearPull
          ? const {}
          : (pullDirections ?? this.pullDirections),
      pullDecided: clearPull ? const {} : (pullDecided ?? this.pullDecided),
      isApplyingPull: isApplyingPull ?? this.isApplyingPull,
      // A notice is a one-shot signal: unless one is being set now, the
      // next state drops it so the same toast cannot fire twice.
      notice: clearNotice ? notice : (notice ?? this.notice),
    );
  }
}
