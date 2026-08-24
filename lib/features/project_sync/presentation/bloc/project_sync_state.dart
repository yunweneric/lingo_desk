import '../../../../core/sync/export.dart';
import '../../../app_management/domain/entities/app.dart';
import '../../domain/entities/sync_report.dart';

abstract class ProjectSyncState {}

class ProjectSyncInitial extends ProjectSyncState {}

/// The folder is being walked.
class ProjectSyncScanning extends ProjectSyncState {
  ProjectSyncScanning({this.app});

  final App? app;
}

class ProjectSyncFailed extends ProjectSyncState {
  ProjectSyncFailed({required this.message, this.app});

  final String message;
  final App? app;
}

/// A scan finished and its report is on screen.
class ProjectSyncReady extends ProjectSyncState {
  ProjectSyncReady({
    required this.app,
    required this.report,
    required this.directions,
    this.decided = const {},
    this.isApplying = false,
    this.errorMessage,
  });

  final App app;
  final SyncReport report;

  /// Chosen direction per [EntryChange.id]. Seeded from the report's
  /// defaults, then overridden as the user picks.
  final Map<String, ChangeDirection> directions;

  /// Ids the user has explicitly ruled on.
  ///
  /// A conflict *has* a default — keep the local value — but that is a
  /// safe placeholder rather than an answer, so the page tracks which
  /// ones have actually been looked at.
  final Set<String> decided;

  final bool isApplying;
  final String? errorMessage;

  bool isDecided(String changeId) => decided.contains(changeId);

  /// Conflicts still waiting on the user.
  int get undecidedConflicts => report.diff.conflicts
      .where((change) => !decided.contains(change.id))
      .length;

  /// How many cells would be written if the sync were applied now.
  int get incomingCount => report.diff.changes
      .where(
        (change) =>
            (directions[change.id] ?? change.defaultDirection) ==
            ChangeDirection.takeIncoming,
      )
      .length;

  bool get canApply => !isApplying && report.diff.hasChanges;

  ProjectSyncReady copyWith({
    App? app,
    SyncReport? report,
    Map<String, ChangeDirection>? directions,
    Set<String>? decided,
    bool? isApplying,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ProjectSyncReady(
      app: app ?? this.app,
      report: report ?? this.report,
      directions: directions ?? this.directions,
      decided: decided ?? this.decided,
      isApplying: isApplying ?? this.isApplying,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// The changes were written; [appliedCount] cells took the disk value.
class ProjectSyncApplied extends ProjectSyncState {
  ProjectSyncApplied({required this.app, required this.appliedCount});

  final App app;
  final int appliedCount;
}
