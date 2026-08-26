import 'package:flutter/material.dart';

import '../../../../core/localization/export.dart';
import '../../../../core/sync/export.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../project_sync/presentation/widgets/sync_change_group.dart';
import '../bloc/cloud_sync_bloc.dart';
import '../bloc/cloud_sync_event.dart';
import '../bloc/cloud_sync_state.dart';

/// The pull review — the same widget the project sync uses, with the
/// incoming side relabelled. Reusing it is what makes a cloud pull
/// conflict-aware without a second implementation of the same decision.
///
/// Lives on its own so both entry points render the identical review: the
/// workspace listing, where it takes over the pane, and the per-app page
/// reached from the editor.
class CloudPullReview extends StatelessWidget {
  const CloudPullReview({
    super.key,
    required this.state,
    required this.bloc,
    this.onCancel,
  });

  final CloudSyncState state;
  final CloudSyncBloc bloc;

  /// Runs instead of the default cancel, for a host that has somewhere to
  /// go back to rather than a pane to restore.
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final report = state.pull!;
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                LocaleKeys.cloudReviewTitle.tr(),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: tokens.foreground,
                ),
              ),
            ),
            TextButton(
              onPressed: onCancel ?? () => bloc.add(CancelPullEvent()),
              child: Text(LocaleKeys.commonCancel.tr()),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          LocaleKeys.syncSummaryTitle.tr(
            namedArgs: {'count': '${report.diff.changes.length}'},
          ),
          style: theme.textTheme.bodySmall?.copyWith(color: tokens.muted),
        ),
        if (state.undecidedConflicts > 0) ...[
          const SizedBox(height: 6),
          Text(
            LocaleKeys.syncUndecided.tr(
              namedArgs: {'count': '${state.undecidedConflicts}'},
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: LingoDeskStatusStyle.resolve(
                tokens,
                LingoDeskStatus.error,
              ).accent,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            TextButton(
              onPressed: () => bloc.add(
                AllPullDirectionsSetEvent(ChangeDirection.takeIncoming),
              ),
              child: Text(LocaleKeys.syncTakeAllDisk.tr()),
            ),
            TextButton(
              onPressed: () =>
                  bloc.add(AllPullDirectionsSetEvent(ChangeDirection.keepLocal)),
              child: Text(LocaleKeys.syncKeepAllMine.tr()),
            ),
            const Spacer(),
            FilledButton(
              onPressed: state.isApplyingPull
                  ? null
                  : () => bloc.add(ApplyPullEvent()),
              child: Text(
                LocaleKeys.cloudApply.tr(
                  namedArgs: {'count': '${state.pullIncomingCount}'},
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final entry in report.diff.byKey.entries)
          SyncChangeGroup(
            translationKey: entry.key,
            changes: entry.value,
            directions: state.pullDirections,
            decided: state.pullDecided,
            incomingLabel: LocaleKeys.cloudValueInCloud.tr(),
            onChangeDirection: (id, direction) =>
                bloc.add(PullDirectionSetEvent(id, direction)),
          ),
      ],
    );
  }
}
