import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/sync/export.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../../core/widgets/lingo_desk_toast.dart';
import '../../../../core/widgets/workspace_scaffold.dart';
import '../../../../core/preferences/auth_controller.dart';
import '../../../app_management/domain/entities/app.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_state.dart';
import '../../../auth/presentation/widgets/account_card.dart';
import '../../../project_sync/presentation/widgets/sync_change_group.dart';
import '../../../settings/presentation/pages/settings_pane.dart';
import '../bloc/cloud_sync_bloc.dart';
import '../bloc/cloud_sync_event.dart';
import '../bloc/cloud_sync_state.dart';
import '../widgets/cloud_app_tile.dart';
import '../widgets/local_app_tile.dart';

/// The signed-in user's cloud workspace: what has been pushed, and the way
/// to pull it back on another machine.
///
/// Nothing on this page happens on its own. Every push, pull and delete is
/// a button, which is the point — local-first means the network is opt-in
/// per action, not a background process.
class CloudWorkspacePage extends StatelessWidget {
  const CloudWorkspacePage({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) => getIt<CloudSyncBloc>()..add(LoadCloudWorkspaceEvent()),
        ),
        // The account lives here now that signing in is its own page: this
        // is the only screen where being signed in changes anything.
        BlocProvider(create: (_) => getIt<AuthBloc>()),
      ],
      child: const _CloudWorkspaceView(),
    );
  }
}

/// Reloads the workspace whenever the account changes.
///
/// Signing in happens on a separate page and signing out happens here, so
/// the listing has to react to both. Watching [AuthController] catches them
/// with one listener instead of guessing from navigation.
class _CloudWorkspaceView extends StatefulWidget {
  const _CloudWorkspaceView();

  @override
  State<_CloudWorkspaceView> createState() => _CloudWorkspaceViewState();
}

class _CloudWorkspaceViewState extends State<_CloudWorkspaceView> {
  final _auth = getIt<AuthController>();

  @override
  void initState() {
    super.initState();
    _auth.addListener(_onAuthChanged);
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    if (mounted) {
      context.read<CloudSyncBloc>().add(LoadCloudWorkspaceEvent());
    }
  }

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<CloudSyncBloc>();

    return SettingsPane(
      title: LocaleKeys.cloudTitle.tr(),
      listenable: _auth,
      builder: (context) => BlocConsumer<CloudSyncBloc, CloudSyncState>(
        listener: (context, state) {
          if (state.notice case final notice?) {
            if (notice.isError) {
              context.showErrorToast(notice.message);
            } else {
              context.showSuccessToast(notice.message);
            }
          }
        },
        builder: (context, state) {
          if (!state.isAvailable) {
            return _Card(
              title: LocaleKeys.authUnavailableTitle.tr(),
              body: LocaleKeys.authUnavailableBody.tr(),
            );
          }

          if (!state.isSignedIn) {
            return _Card(
              title: LocaleKeys.cloudSignedOutTitle.tr(),
              body: LocaleKeys.cloudSignedOutBody.tr(),
              action: FilledButton(
                // Pushed, not gone to, so closing the auth page comes back
                // here; the listener above then reloads the listing.
                onPressed: () => context.push(AppRoutes.auth),
                child: Text(LocaleKeys.authSignIn.tr()),
              ),
            );
          }

          if (state.isLoading) {
            return const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            );
          }

          // The review takes over the pane while it is open: choosing
          // between two values needs the width, and it is a modal decision
          // in any case.
          if (state.pull != null) {
            return _PullReview(state: state, bloc: bloc);
          }

          return _Listing(state: state, bloc: bloc);
        },
      ),
    );
  }
}

class _Listing extends StatelessWidget {
  const _Listing({required this.state, required this.bloc});

  final CloudSyncState state;
  final CloudSyncBloc bloc;

  @override
  Widget build(BuildContext context) {
    final localById = {for (final app in state.localApps) app.id: app};
    final cloudIds = {for (final app in state.cloudApps) app.id};
    final remoteOnly = state.remoteOnly;
    // Apps here that the workspace has never seen. Listed last and
    // never acted on automatically — pushing is always a button press.
    final localOnly = [
      for (final app in state.localApps)
        if (!cloudIds.contains(app.id)) app,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Who is signed in, and the way out. This is the account's only
        // home now that signing in moved to its own page.
        if (getIt<AuthController>().user case final user?) ...[
          // Busy comes from the auth bloc, not the cloud one: signing out
          // is what disables this card, and a push in progress is not.
          BlocBuilder<AuthBloc, AuthFormState>(
            builder: (context, auth) =>
                AccountCard(user: user, isBusy: auth.isBusy),
          ),
          const SizedBox(height: 4),
        ],
        if (state.cloudApps.any((app) => localById.containsKey(app.id))) ...[
          _SectionHeader(title: LocaleKeys.cloudInWorkspaceTitle.tr()),
          for (final cloudApp in state.cloudApps)
            if (localById[cloudApp.id] case final local?)
              _cloudTile(cloudApp.id, local, context),
        ],
        if (remoteOnly.isNotEmpty) ...[
          _SectionHeader(
            title: LocaleKeys.cloudRemoteOnlyTitle.tr(),
            body: LocaleKeys.cloudRemoteOnlyBody.tr(),
          ),
          for (final cloudApp in remoteOnly)
            _cloudTile(cloudApp.id, null, context),
        ],
        if (localOnly.isNotEmpty) ...[
          _SectionHeader(
            title: LocaleKeys.cloudLocalOnlyTitle.tr(),
            body: LocaleKeys.cloudLocalOnlyBody.tr(),
          ),
          for (final app in localOnly)
            LocalAppTile(
              app: app,
              isBusy: state.busyAppId == app.id,
              isPushed: false,
              onPush: state.busyAppId == null
                  ? () => bloc.add(PushAppEvent(app))
                  : null,
            ),
        ],
        if (state.cloudApps.isEmpty && localOnly.isEmpty)
          _Card(
            title: LocaleKeys.cloudEmptyTitle.tr(),
            body: LocaleKeys.cloudEmptyBody.tr(),
          ),
      ],
    );
  }

  /// A workspace app, with a re-push button beside it when a local copy
  /// exists to push.
  Widget _cloudTile(String id, App? local, BuildContext context) {
    final tile = _tileFor(id, local, context);
    if (local == null) {
      return tile;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile,
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: state.busyAppId == null
                  ? () => bloc.add(PushAppEvent(local))
                  : null,
              child: Text(LocaleKeys.cloudRepush.tr()),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tileFor(String id, App? local, BuildContext context) {
    final cloudApp = state.cloudApps.firstWhere((app) => app.id == id);
    final isBusy = state.busyAppId == id;

    return CloudAppTile(
      cloudApp: cloudApp,
      localApp: local,
      isBusy: isBusy,
      onPull: isBusy
          ? null
          : () => bloc.add(
              local == null ? PullNewAppEvent(id) : PreparePullEvent(id),
            ),
      onDelete: isBusy
          ? null
          : () => _confirmDelete(context, id, cloudApp.name),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    String id,
    String name,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(LocaleKeys.cloudDeleteTitle.tr(namedArgs: {'name': name})),
        content: Text(LocaleKeys.cloudDeleteBody.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(LocaleKeys.commonCancel.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(LocaleKeys.commonDelete.tr()),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      bloc.add(DeleteCloudAppEvent(id));
    }
  }
}

/// The pull review — the same widget the project sync uses, with the
/// incoming side relabelled. Reusing it is what makes a cloud pull
/// conflict-aware without a second implementation of the same decision.
class _PullReview extends StatelessWidget {
  const _PullReview({required this.state, required this.bloc});

  final CloudSyncState state;
  final CloudSyncBloc bloc;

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
              onPressed: () => bloc.add(CancelPullEvent()),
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
              onPressed: () => bloc.add(
                AllPullDirectionsSetEvent(ChangeDirection.keepLocal),
              ),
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

/// Heading above a group of tiles.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.body});

  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: tokens.foreground,
            ),
          ),
          if (body case final body?) ...[
            const SizedBox(height: 2),
            Text(
              body,
              style: theme.textTheme.bodySmall?.copyWith(color: tokens.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.body, this.action});

  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);

    return WorkspaceSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: tokens.foreground,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: theme.textTheme.bodySmall?.copyWith(color: tokens.muted),
          ),
          if (action case final action?) ...[
            const SizedBox(height: 12),
            action,
          ],
        ],
      ),
    );
  }
}
