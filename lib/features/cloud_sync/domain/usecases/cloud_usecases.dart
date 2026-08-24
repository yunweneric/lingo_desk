import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/sync/export.dart';
import '../../../../core/usecases/usecase.dart';
import '../../../app_management/domain/entities/app.dart';
import '../entities/cloud_app.dart';
import '../entities/cloud_pull.dart';
import '../repositories/cloud_sync_repository.dart';

/// Lists what the signed-in user has in their workspace.
class ListCloudApps implements UseCase<List<CloudApp>, NoParams> {
  ListCloudApps(this.repository);

  final CloudSyncRepository repository;

  @override
  Future<Either<Failure, List<CloudApp>>> call(NoParams params) =>
      repository.listApps();
}

/// Uploads one app. Explicit by design — nothing pushes on its own.
class PushAppToCloud implements UseCase<CloudApp, App> {
  PushAppToCloud(this.repository);

  final CloudSyncRepository repository;

  @override
  Future<Either<Failure, CloudApp>> call(App app) => repository.pushApp(app);
}

/// Reads the cloud copy and reports what differs, without writing.
class PrepareCloudPull implements UseCase<CloudPullReport, String> {
  PrepareCloudPull(this.repository);

  final CloudSyncRepository repository;

  @override
  Future<Either<Failure, CloudPullReport>> call(String appId) =>
      repository.preparePull(appId);
}

class ApplyCloudPullParams {
  const ApplyCloudPullParams({required this.report, required this.directions});

  final CloudPullReport report;
  final Map<String, ChangeDirection> directions;
}

/// Writes the accepted cloud values into local storage.
class ApplyCloudPull implements UseCase<int, ApplyCloudPullParams> {
  ApplyCloudPull(this.repository);

  final CloudSyncRepository repository;

  @override
  Future<Either<Failure, int>> call(ApplyCloudPullParams params) =>
      repository.applyPull(params.report, params.directions);
}

/// Brings down an app that exists in the workspace but not on this
/// machine.
class PullNewCloudApp implements UseCase<App, String> {
  PullNewCloudApp(this.repository);

  final CloudSyncRepository repository;

  @override
  Future<Either<Failure, App>> call(String appId) =>
      repository.pullNewApp(appId);
}

/// Deletes the workspace copy, leaving the local app alone.
class DeleteCloudApp implements UseCase<void, String> {
  DeleteCloudApp(this.repository);

  final CloudSyncRepository repository;

  @override
  Future<Either<Failure, void>> call(String appId) =>
      repository.deleteApp(appId);
}
