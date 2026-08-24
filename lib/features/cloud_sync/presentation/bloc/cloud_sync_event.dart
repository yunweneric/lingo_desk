import '../../../../core/sync/export.dart';
import '../../../app_management/domain/entities/app.dart';

abstract class CloudSyncEvent {}

/// Loads the workspace listing plus the local apps it is compared against.
class LoadCloudWorkspaceEvent extends CloudSyncEvent {}

/// Uploads one local app.
class PushAppEvent extends CloudSyncEvent {
  PushAppEvent(this.app);

  final App app;
}

/// Reads the cloud copy and opens the review.
class PreparePullEvent extends CloudSyncEvent {
  PreparePullEvent(this.appId);

  final String appId;
}

class PullDirectionSetEvent extends CloudSyncEvent {
  PullDirectionSetEvent(this.changeId, this.direction);

  final String changeId;
  final ChangeDirection direction;
}

class AllPullDirectionsSetEvent extends CloudSyncEvent {
  AllPullDirectionsSetEvent(this.direction);

  final ChangeDirection direction;
}

/// Writes the accepted cloud values.
class ApplyPullEvent extends CloudSyncEvent {}

/// Leaves the review without writing anything.
class CancelPullEvent extends CloudSyncEvent {}

/// Brings down an app that has no local copy.
class PullNewAppEvent extends CloudSyncEvent {
  PullNewAppEvent(this.appId);

  final String appId;
}

class DeleteCloudAppEvent extends CloudSyncEvent {
  DeleteCloudAppEvent(this.appId);

  final String appId;
}
