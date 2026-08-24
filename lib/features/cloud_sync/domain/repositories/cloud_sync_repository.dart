import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/sync/export.dart';
import '../../../app_management/domain/entities/app.dart';
import '../entities/cloud_app.dart';
import '../entities/cloud_pull.dart';

/// Push and pull between local storage and the signed-in user's own
/// Firestore workspace.
///
/// Every method requires a signed-in user and returns a [CloudFailure]
/// otherwise. Nothing here runs on its own: the app is local-first, and
/// data leaves the machine only when one of these is called from a button.
abstract class CloudSyncRepository {
  /// Apps in the workspace, newest push first.
  Future<Either<Failure, List<CloudApp>>> listApps();

  /// Uploads an app's metadata and every translation entry.
  Future<Either<Failure, CloudApp>> pushApp(App app);

  /// Reads the cloud copy and diffs it against local storage.
  ///
  /// Reads only — [applyPull] does the writing.
  Future<Either<Failure, CloudPullReport>> preparePull(String appId);

  /// Applies the resolved changes and moves the cloud baseline forward.
  ///
  /// Returns how many cells took the cloud value.
  Future<Either<Failure, int>> applyPull(
    CloudPullReport report,
    Map<String, ChangeDirection> directions,
  );

  /// Creates a local app from a cloud one that has no local copy yet.
  Future<Either<Failure, App>> pullNewApp(String appId);

  /// Removes an app from the workspace. The local copy is untouched.
  Future<Either<Failure, void>> deleteApp(String appId);
}
