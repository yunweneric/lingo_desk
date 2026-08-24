import '../../../../core/sync/export.dart';
import 'cloud_app.dart';

/// What a pull found, before anything is applied.
///
/// Same shape as a project sync report and for the same reason: the user
/// sees both sides of every difference and rules on the conflicts. A pull
/// that silently replaced local work would be the exact failure the sync
/// feature exists to avoid, so it goes through the same review.
class CloudPullReport {
  const CloudPullReport({
    required this.app,
    required this.diff,
    required this.cloudEntries,
    required this.languages,
    required this.isFirstPull,
  });

  final CloudApp app;
  final EntryDiff diff;

  /// `key -> {language: value}` as the workspace holds it.
  final EntryMap cloudEntries;

  /// Languages compared: those the cloud copy carries.
  final Set<String> languages;

  /// True when there was no cloud baseline, so one was seeded locally.
  final bool isFirstPull;

  bool get hasChanges => diff.hasChanges;
}
