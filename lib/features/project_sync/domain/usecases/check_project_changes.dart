import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../../../app_management/domain/entities/app.dart';
import '../entities/sync_report.dart';
import '../repositories/project_sync_repository.dart';

/// Re-reads the app's project folder and reports what changed on either
/// side since the last sync.
///
/// Reads only — nothing is written until the user has seen the report and
/// [ApplyProjectSync] runs.
class CheckProjectChanges implements UseCase<SyncReport, App> {
  CheckProjectChanges(this.repository);

  final ProjectSyncRepository repository;

  @override
  Future<Either<Failure, SyncReport>> call(App app) =>
      repository.checkForChanges(app);
}
