sealed class UpdateEvent {
  const UpdateEvent();
}

/// Ask GitHub whether there is a newer release.
///
/// [manual] means a person pressed a button: it ignores the "checked
/// recently" gate and the automatic-checks preference, and it makes the
/// result visible even when there is nothing to install. A background
/// check that finds nothing says nothing.
class CheckForUpdates extends UpdateEvent {
  const CheckForUpdates({this.manual = false});

  final bool manual;
}

class DownloadUpdate extends UpdateEvent {
  const DownloadUpdate();
}

class CancelDownload extends UpdateEvent {
  const CancelDownload();
}

/// Swap the staged bundle in and relaunch. The app does not come back.
class InstallUpdate extends UpdateEvent {
  const InstallUpdate();
}

/// Stop offering this particular release.
class SkipThisVersion extends UpdateEvent {
  const SkipThisVersion();
}

/// Open the folder holding a build that was downloaded to be run by hand.
class RevealDownload extends UpdateEvent {
  const RevealDownload();
}

/// Turn the daily background check on or off.
class SetAutomaticChecks extends UpdateEvent {
  const SetAutomaticChecks(this.enabled);

  final bool enabled;
}

/// The running bundle's version and install location, read once at
/// startup. Emitted by the bloc itself.
class UpdateBootstrapped extends UpdateEvent {
  const UpdateBootstrapped({
    required this.currentVersion,
    required this.canInstallInPlace,
    required this.automaticChecks,
    this.lastCheckedAt,
  });

  final String currentVersion;
  final bool canInstallInPlace;
  final bool automaticChecks;
  final DateTime? lastCheckedAt;
}

/// Bytes have landed. Private to the bloc.
class UpdateProgressed extends UpdateEvent {
  const UpdateProgressed(this.received, this.total);

  final int received;
  final int total;
}
