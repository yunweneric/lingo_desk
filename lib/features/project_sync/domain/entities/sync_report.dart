import '../../../../core/sync/export.dart';
import '../../../file_upload/domain/entities/scanned_project.dart';

/// What a re-read of an app's linked project folder found.
///
/// Carries the disk state alongside the diff so applying the result does
/// not have to walk the folder a second time — and, more importantly, so
/// the baseline written afterwards is exactly what was compared against.
class SyncReport {
  const SyncReport({
    required this.appId,
    required this.rootPath,
    required this.scannedAt,
    required this.diff,
    required this.diskEntries,
    required this.syncedLanguages,
    required this.newLanguages,
    required this.missingLanguages,
    required this.skipped,
    required this.isFirstSync,
  });

  final String appId;

  /// Folder that was read, i.e. `App.projectPath`.
  final String rootPath;

  final DateTime scannedAt;

  final EntryDiff diff;

  /// `key -> {language: value}` as the folder holds it right now,
  /// restricted to [syncedLanguages].
  final EntryMap diskEntries;

  /// Languages the app tracks *and* the folder has files for. Only these
  /// are compared — see [EntryDiffer.diff].
  final Set<String> syncedLanguages;

  /// Locales with files on disk that the app does not track yet. Offered
  /// as target languages rather than synced silently.
  final List<String> newLanguages;

  /// Languages the app tracks that the folder has no file for. Reported,
  /// never treated as a mass deletion.
  final List<String> missingLanguages;

  /// Files the scan could not read or resolve to a language.
  final List<SkippedScanFile> skipped;

  /// Whether this app had no baseline, so one was seeded from its current
  /// contents. The first run after adopting sync is expected to be noisy.
  final bool isFirstSync;

  bool get hasChanges => diff.hasChanges;

  /// True when there is nothing at all to tell the user about.
  bool get isClean =>
      !diff.hasChanges && newLanguages.isEmpty && skipped.isEmpty;
}
