import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/responsive/breakpoints.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/widgets/lingo_desk_icon.dart';
import '../../../../core/widgets/lingo_desk_toast.dart';
import '../../../../core/widgets/workspace_page_header.dart';
import '../../../../core/widgets/workspace_scaffold.dart';
import '../../../app_management/domain/entities/app.dart';
import '../../domain/entities/cloud_app.dart';
import '../bloc/cloud_sync_bloc.dart';
import '../bloc/cloud_sync_event.dart';
import '../bloc/cloud_sync_state.dart';
import '../widgets/cloud_pull_review.dart';

/// Past this, the two columns of a diff stop being a comparison and
/// become two paragraphs at opposite ends of the window.
const double _maxContentWidth = 1000;

/// One app's half of the cloud workspace, reached from the editor.
///
/// The workspace page answers "what is in my account"; this one answers
/// "what about the app I am working on" — the same two actions, without
/// having to find the app in a list of every app. Both run through the
/// same bloc and show the same review, so a pull started here and a pull
/// started there are the same operation.
///
/// Nothing happens on open beyond reading the listing: pushing and
/// pulling are button presses, which is what local-first means here.
class AppCloudSyncPage extends StatelessWidget {
  const AppCloudSyncPage({super.key, required this.appId});

  final String appId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<CloudSyncBloc>()..add(LoadCloudWorkspaceEvent()),
      child: _AppCloudSyncView(appId: appId),
    );
  }
}

class _AppCloudSyncView extends StatelessWidget {
  const _AppCloudSyncView({required this.appId});

  final String appId;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final bloc = context.read<CloudSyncBloc>();

    return BlocConsumer<CloudSyncBloc, CloudSyncState>(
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
        final local = _localApp(state);
        final cloud = _cloudApp(state);
        final isBusy = state.busyAppId == appId;
        final canAct = state.isAvailable && state.isSignedIn && !isBusy;

        final push = FilledButton.icon(
          onPressed: canAct && local != null
              ? () => bloc.add(PushAppEvent(local))
              : null,
          icon: const LingoDeskIcon(
            HugeIcons.strokeRoundedCloudUpload,
            size: 16,
            color: Colors.white,
          ),
          label: Text(
            cloud == null
                ? LocaleKeys.cloudPush.tr()
                : LocaleKeys.cloudRepush.tr(),
          ),
        );
        // Nothing to pull until a copy exists up there; the button says so
        // by being disabled rather than by failing when pressed.
        final pull = OutlinedButton.icon(
          onPressed: canAct && cloud != null && state.pull == null
              ? () => bloc.add(PreparePullEvent(appId))
              : null,
          icon: const LingoDeskIcon(
            HugeIcons.strokeRoundedCloudDownload,
            size: 16,
          ),
          label: Text(LocaleKeys.cloudPull.tr()),
        );

        return ColoredBox(
          color: tokens.background,
          child: SafeArea(
            child: Column(
              children: [
                WorkspacePageHeader(
                  breadcrumb: [
                    Crumb.workspace,
                    Crumb(LocaleKeys.navApps.tr(), route: AppRoutes.apps),
                    if (local case final app?) Crumb(app.name),
                    Crumb(LocaleKeys.cloudBreadcrumb.tr()),
                  ],
                  actions: [pull, push],
                  // A phone wraps two buttons into two ragged rows; one
                  // row of equals is the same information in less chrome.
                  compactActions: [
                    Row(
                      children: [
                        Expanded(child: pull),
                        const SizedBox(width: 8),
                        Expanded(child: push),
                      ],
                    ),
                  ],
                ),
                Expanded(
                  child: ResponsiveBuilder(
                    builder: (context, size, _) {
                      return SingleChildScrollView(
                        padding: EdgeInsets.all(size.pagePadding),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: _maxContentWidth,
                            ),
                            child: _Body(
                              state: state,
                              bloc: bloc,
                              local: local,
                              cloud: cloud,
                              isBusy: isBusy,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  App? _localApp(CloudSyncState state) {
    for (final app in state.localApps) {
      if (app.id == appId) {
        return app;
      }
    }
    return null;
  }

  CloudApp? _cloudApp(CloudSyncState state) {
    for (final app in state.cloudApps) {
      if (app.id == appId) {
        return app;
      }
    }
    return null;
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.state,
    required this.bloc,
    required this.local,
    required this.cloud,
    required this.isBusy,
  });

  final CloudSyncState state;
  final CloudSyncBloc bloc;
  final App? local;
  final CloudApp? cloud;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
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
          // Pushed, not gone to, so closing the auth page comes back here;
          // the bloc reloads when the account changes.
          onPressed: () => context.push(AppRoutes.auth),
          child: Text(LocaleKeys.authSignIn.tr()),
        ),
      );
    }

    if (state.isLoading || (isBusy && state.pull == null)) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }

    // The review takes the page over while it is open: choosing between
    // two values needs the width, and it is a modal decision in any case.
    if (state.pull != null) {
      return CloudPullReview(state: state, bloc: bloc);
    }

    return _Status(local: local, cloud: cloud);
  }
}

/// Where this app stands with the workspace, and what each button would
/// do about it.
class _Status extends StatelessWidget {
  const _Status({required this.local, required this.cloud});

  final App? local;
  final CloudApp? cloud;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);
    final pushed = cloud;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WorkspaceSurface(
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: tokens.active,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: tokens.border),
                ),
                child: Center(
                  child: LingoDeskIcon(
                    pushed == null
                        ? HugeIcons.strokeRoundedCloudUpload
                        : HugeIcons.strokeRoundedCloud,
                    size: 20,
                    color: pushed == null ? tokens.muted : tokens.accent,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pushed == null
                          ? LocaleKeys.cloudLocalOnlyTitle.tr()
                          : LocaleKeys.cloudInWorkspaceTitle.tr(),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: tokens.foreground,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      pushed == null
                          ? LocaleKeys.cloudLocalOnlyBody.tr()
                          : '${LocaleKeys.cloudKeyCount.tr(namedArgs: {'count': '${pushed.keyCount}'})}'
                                '  ·  '
                                '${LocaleKeys.cloudPushedAt.tr(namedArgs: {'time': DateFormatter.relative(pushed.pushedAt)})}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: tokens.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // What each button in the header does, said once here rather than
        // in two tooltips nobody opens before pressing.
        _Hint(
          icon: HugeIcons.strokeRoundedCloudUpload,
          title: pushed == null
              ? LocaleKeys.cloudPush.tr()
              : LocaleKeys.cloudRepush.tr(),
          body: LocaleKeys.cloudPushHint.tr(),
          tokens: tokens,
        ),
        const SizedBox(height: 10),
        _Hint(
          icon: HugeIcons.strokeRoundedCloudDownload,
          title: LocaleKeys.cloudPull.tr(),
          body: LocaleKeys.cloudPullHint.tr(),
          tokens: tokens,
        ),
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({
    required this.icon,
    required this.title,
    required this.body,
    required this.tokens,
  });

  final List<List<dynamic>> icon;
  final String title;
  final String body;
  final LingoDeskTokens tokens;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: LingoDeskIcon(icon, size: 16, color: tokens.muted),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: tokens.foreground,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: theme.textTheme.bodySmall?.copyWith(color: tokens.muted),
              ),
            ],
          ),
        ),
      ],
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
