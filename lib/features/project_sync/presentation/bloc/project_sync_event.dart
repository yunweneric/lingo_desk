import '../../../../core/sync/export.dart';

abstract class ProjectSyncEvent {}

/// Loads the app and re-reads its project folder.
class LoadProjectSyncEvent extends ProjectSyncEvent {
  LoadProjectSyncEvent(this.appId);

  final String appId;
}

/// Re-runs the scan, e.g. after the user edited files on disk with the
/// review sheet already open.
class RefreshProjectSyncEvent extends ProjectSyncEvent {}

/// Sets the direction for one change.
class ChangeDirectionSetEvent extends ProjectSyncEvent {
  ChangeDirectionSetEvent(this.changeId, this.direction);

  final String changeId;
  final ChangeDirection direction;
}

/// Sets the direction for every change under one translation key.
class KeyDirectionSetEvent extends ProjectSyncEvent {
  KeyDirectionSetEvent(this.key, this.direction);

  final String key;
  final ChangeDirection direction;
}

/// Sets the direction for every change in the report at once.
class AllDirectionsSetEvent extends ProjectSyncEvent {
  AllDirectionsSetEvent(this.direction);

  final ChangeDirection direction;
}

/// Writes the resolved changes into local storage.
class ApplyProjectSyncEvent extends ProjectSyncEvent {}

/// Adds locales found on disk to the app's target languages, then
/// re-scans so their keys come in on the next pass.
class AdoptNewLanguagesEvent extends ProjectSyncEvent {
  AdoptNewLanguagesEvent(this.languages);

  final List<String> languages;
}
