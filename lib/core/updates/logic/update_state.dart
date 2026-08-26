import '../github_release_client.dart';
import '../update_release.dart';

enum UpdateStatus {
  /// Nothing has happened yet, or the last thing that did is no longer
  /// worth showing.
  idle,

  checking,

  /// Checked, and this is the newest there is.
  upToDate,

  /// A newer release exists and has not been downloaded.
  available,

  /// A newer release exists but publishes nothing this platform can run —
  /// Linux, iOS, or a release whose build job failed.
  noBuild,

  downloading,

  /// Downloaded; the native side is unpacking and checking it.
  verifying,

  /// Checked and staged. One button away from being installed.
  readyToInstall,

  /// The swap is under way. The app is about to quit.
  installing,

  /// Fetched into the Downloads folder for the user to run themselves —
  /// Windows and Android, and macOS when the app cannot replace itself
  /// where it is installed.
  downloaded,

  failed,
}

class UpdateState {
  const UpdateState({
    this.status = UpdateStatus.idle,
    this.release,
    this.currentVersion = '',
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.lastCheckedAt,
    this.automaticChecks = true,
    this.canInstallInPlace = false,
    this.errorCode,
    this.checkFailure,
    this.canRetryManually = false,
    this.savedPath,
  });

  final UpdateStatus status;

  /// The release under consideration. Present in every state from
  /// [UpdateStatus.available] onwards, and also in [UpdateStatus.upToDate]
  /// — a check that finds the newest release is already installed still
  /// knows which release that was.
  final UpdateRelease? release;

  final String currentVersion;

  final int receivedBytes;
  final int totalBytes;

  final DateTime? lastCheckedAt;

  /// Whether the daily background check is allowed to run.
  final bool automaticChecks;

  /// Whether the app is installed somewhere it can replace itself. False
  /// while running from a disk image, and on every platform but macOS.
  final bool canInstallInPlace;

  /// Why the last step failed, as a stable identifier the card maps to a
  /// localised sentence. Native codes come from `Updater.swift`.
  final String? errorCode;

  /// Set instead of [errorCode] when it was the check itself that could
  /// not be made.
  final UpdateFailure? checkFailure;

  /// Whether the failure is the kind a user can work around by installing
  /// the disk image by hand, which decides whether it comes with a way out.
  final bool canRetryManually;

  /// Where a hand-installed build landed, once one has.
  final String? savedPath;

  bool get isBusy => switch (status) {
    UpdateStatus.checking ||
    UpdateStatus.downloading ||
    UpdateStatus.verifying ||
    UpdateStatus.installing => true,
    _ => false,
  };

  /// True once there is something the user could act on.
  bool get hasUpdate => switch (status) {
    UpdateStatus.available ||
    UpdateStatus.downloading ||
    UpdateStatus.verifying ||
    UpdateStatus.readyToInstall ||
    UpdateStatus.installing ||
    UpdateStatus.downloaded => release != null,
    _ => false,
  };

  /// Null while the total is unknown, so the bar can stay indeterminate
  /// rather than sitting at zero.
  double? get progress {
    if (status != UpdateStatus.downloading) {
      return null;
    }
    if (totalBytes <= 0) {
      return null;
    }
    return (receivedBytes / totalBytes).clamp(0.0, 1.0);
  }

  UpdateState copyWith({
    UpdateStatus? status,
    UpdateRelease? release,
    String? currentVersion,
    int? receivedBytes,
    int? totalBytes,
    DateTime? lastCheckedAt,
    bool? automaticChecks,
    bool? canInstallInPlace,
    String? errorCode,
    UpdateFailure? checkFailure,
    bool? canRetryManually,
    String? savedPath,
    bool clearError = false,
    bool clearRelease = false,
    bool clearSavedPath = false,
  }) => UpdateState(
    status: status ?? this.status,
    release: clearRelease ? null : (release ?? this.release),
    currentVersion: currentVersion ?? this.currentVersion,
    receivedBytes: receivedBytes ?? this.receivedBytes,
    totalBytes: totalBytes ?? this.totalBytes,
    lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
    automaticChecks: automaticChecks ?? this.automaticChecks,
    canInstallInPlace: canInstallInPlace ?? this.canInstallInPlace,
    errorCode: clearError ? null : (errorCode ?? this.errorCode),
    checkFailure: clearError ? null : (checkFailure ?? this.checkFailure),
    canRetryManually: clearError
        ? false
        : (canRetryManually ?? this.canRetryManually),
    savedPath: clearSavedPath ? null : (savedPath ?? this.savedPath),
  );

  @override
  bool operator ==(Object other) =>
      other is UpdateState &&
      other.status == status &&
      other.release == release &&
      other.currentVersion == currentVersion &&
      other.receivedBytes == receivedBytes &&
      other.totalBytes == totalBytes &&
      other.lastCheckedAt == lastCheckedAt &&
      other.automaticChecks == automaticChecks &&
      other.canInstallInPlace == canInstallInPlace &&
      other.errorCode == errorCode &&
      other.checkFailure == checkFailure &&
      other.canRetryManually == canRetryManually &&
      other.savedPath == savedPath;

  @override
  int get hashCode => Object.hash(
    status,
    release,
    currentVersion,
    receivedBytes,
    totalBytes,
    lastCheckedAt,
    automaticChecks,
    canInstallInPlace,
    errorCode,
    checkFailure,
    canRetryManually,
    savedPath,
  );
}
