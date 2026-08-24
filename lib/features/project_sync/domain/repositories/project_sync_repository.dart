import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/sync/export.dart';
import '../../../app_management/domain/entities/app.dart';
import '../entities/sync_report.dart';

/// Reconciles an app's stored translations with the project folder it was
/// imported from.
abstract class ProjectSyncRepository {
  /// Re-reads the linked folder and classifies every difference against
  /// the baseline recorded at the last sync.
  Future<Either<Failure, SyncReport>> checkForChanges(App app);

  /// Applies [directions] to [report]'s changes and records the disk state
  /// as the new baseline.
  ///
  /// Returns how many cells were actually written.
  Future<Either<Failure, int>> applyChanges(
    SyncReport report,
    Map<String, ChangeDirection> directions,
  );

  /// Records what the folder currently holds as the baseline, without
  /// changing any translation.
  ///
  /// Called after an import and after a write-back to the project, so the
  /// next check starts from the state the two sides actually share.
  Future<Either<Failure, void>> recordBaseline({
    required String appId,
    required EntryMap diskEntries,
    required Set<String> languages,
    required String rootPath,
  });
}
