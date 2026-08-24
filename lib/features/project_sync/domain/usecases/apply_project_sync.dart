import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/sync/export.dart';
import '../../../../core/usecases/usecase.dart';
import '../entities/sync_report.dart';
import '../repositories/project_sync_repository.dart';

class ApplyProjectSyncParams {
  const ApplyProjectSyncParams({
    required this.report,
    required this.directions,
  });

  final SyncReport report;

  /// Chosen direction per [EntryChange.id]. A change left out falls back
  /// to its default, which takes unambiguous incoming changes and holds
  /// back conflicts.
  final Map<String, ChangeDirection> directions;
}

/// Writes the accepted changes into local storage and moves the baseline
/// forward to the disk state that was just read.
///
/// Deliberately does not write to disk: pushing the merged result back into
/// the project is the existing "Save to project" export, and keeping the
/// two separate means a sync can never surprise anyone by editing their
/// source files.
class ApplyProjectSync implements UseCase<int, ApplyProjectSyncParams> {
  ApplyProjectSync(this.repository);

  final ProjectSyncRepository repository;

  @override
  Future<Either<Failure, int>> call(ApplyProjectSyncParams params) =>
      repository.applyChanges(params.report, params.directions);
}
