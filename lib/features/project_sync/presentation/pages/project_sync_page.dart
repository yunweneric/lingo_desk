import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/constants/languages.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/responsive/breakpoints.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/sync/export.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../../core/widgets/lingo_desk_icon.dart';
import '../../../../core/widgets/lingo_desk_toast.dart';
import '../../../../core/widgets/workspace_page_header.dart';
import '../../../../core/widgets/workspace_scaffold.dart';
import '../../../app_management/domain/entities/app.dart';
import '../bloc/project_sync_bloc.dart';
import '../bloc/project_sync_event.dart';
import '../bloc/project_sync_state.dart';
import '../widgets/sync_change_group.dart';
import '../widgets/sync_change_kind_badge.dart';

/// Reconciles an app with the project folder it was imported from.
///
/// Read first, write only on request: the scan runs on open, every
/// difference is shown with both values side by side, and nothing reaches
/// storage until Apply. Conflicts default to keeping the local value, but
/// are counted as undecided until the user actually rules on them.
class ProjectSyncPage extends StatelessWidget {
  const ProjectSyncPage({super.key, required this.appId});

  final String appId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<ProjectSyncBloc>()..add(LoadProjectSyncEvent(appId)),
      child: const _ProjectSyncView(),
    );
  }
}

class _ProjectSyncView extends StatelessWidget {
  const _ProjectSyncView();

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);

    return BlocConsumer<ProjectSyncBloc, ProjectSyncState>(
      listener: (context, state) {
        if (state is ProjectSyncApplied) {
          context.showSuccessToast(
            state.appliedCount == 0
                ? LocaleKeys.syncAppliedNoneToast.tr()
                : LocaleKeys.syncAppliedToast.tr(
                    namedArgs: {'count': '${state.appliedCount}'},
                  ),
          );
          context.pushReplacement(AppRoutes.editor(state.app.id));
        }
        if (state is ProjectSyncReady && state.errorMessage != null) {
          context.showErrorToast(state.errorMessage!);
        }
      },
      builder: (context, state) {
        final ready = state is ProjectSyncReady ? state : null;

        return ColoredBox(
          color: tokens.background,
          child: SafeArea(
            child: Column(
              children: [
                WorkspacePageHeader(
                  breadcrumb: [
                    Crumb.workspace,
                    Crumb(LocaleKeys.navApps.tr(), route: AppRoutes.apps),
                    if (_appOf(state) case final app?) Crumb(app.name),
                    Crumb(LocaleKeys.syncBreadcrumb.tr()),
                  ],
                  actions: [
                    OutlinedButton.icon(
                      onPressed: state is ProjectSyncScanning
                          ? null
                          : () => context.read<ProjectSyncBloc>().add(
                              RefreshProjectSyncEvent(),
                            ),
                      icon: const LingoDeskIcon(
                        HugeIcons.strokeRoundedRefresh,
                        size: 16,
                      ),
                      label: Text(LocaleKeys.syncRecheck.tr()),
                    ),
                    FilledButton.icon(
                      onPressed: ready != null && ready.canApply
                          ? () => context.read<ProjectSyncBloc>().add(
                              ApplyProjectSyncEvent(),
                            )
                          : null,
                      icon: const LingoDeskIcon(
                        HugeIcons.strokeRoundedTick02,
                        size: 16,
                      ),
                      label: Text(_applyLabel(ready)),
                    ),
                  ],
                ),
                Expanded(child: _Body(state: state)),
              ],
            ),
          ),
        );
      },
    );
  }

  static String _applyLabel(ProjectSyncReady? ready) {
    if (ready == null) {
      return LocaleKeys.syncApplyNone.tr();
    }
    if (ready.isApplying) {
      return LocaleKeys.syncApplying.tr();
    }
    final count = ready.incomingCount;
    return count == 0
        ? LocaleKeys.syncApplyNone.tr()
        : LocaleKeys.syncApply.tr(namedArgs: {'count': '$count'});
  }

  static App? _appOf(ProjectSyncState state) => switch (state) {
    ProjectSyncReady(:final app) => app,
    ProjectSyncScanning(:final app) => app,
    ProjectSyncFailed(:final app) => app,
    ProjectSyncApplied(:final app) => app,
    _ => null,
  };
}

class _Body extends StatelessWidget {
  const _Body({required this.state});

  final ProjectSyncState state;

  @override
  Widget build(BuildContext context) {
    if (state is ProjectSyncScanning || state is ProjectSyncInitial) {
      return _Centered(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(strokeWidth: 2),
            const SizedBox(height: 16),
            Text(LocaleKeys.syncScanning.tr()),
          ],
        ),
      );
    }

    if (state case final ProjectSyncFailed failed) {
      return _Centered(child: _Message(text: failed.message, isError: true));
    }

    if (state case final ProjectSyncReady ready) {
      return _Report(state: ready);
    }

    return const SizedBox.shrink();
  }
}

class _Report extends StatelessWidget {
  const _Report({required this.state});

  final ProjectSyncReady state;

  @override
  Widget build(BuildContext context) {
    final report = state.report;
    final bloc = context.read<ProjectSyncBloc>();
    final grouped = report.diff.byKey;

    return ResponsiveBuilder(
      builder: (context, size, _) {
        return ListView(
          padding: EdgeInsets.symmetric(
            horizontal: size.pagePadding,
            vertical: 20,
          ),
          children: [
            _FolderCard(state: state),
            const SizedBox(height: 12),
            if (report.isFirstSync) ...[
              _Notice(
                status: LingoDeskStatus.info,
                title: LocaleKeys.syncFirstRunTitle.tr(),
                body: LocaleKeys.syncFirstRunBody.tr(),
              ),
              const SizedBox(height: 12),
            ],
            if (report.newLanguages.isNotEmpty) ...[
              _Notice(
                status: LingoDeskStatus.info,
                title: LocaleKeys.syncNewLanguagesTitle.tr(),
                body: LocaleKeys.syncNewLanguagesBody.tr(
                  namedArgs: {'languages': _names(report.newLanguages)},
                ),
                action: TextButton(
                  onPressed: () =>
                      bloc.add(AdoptNewLanguagesEvent(report.newLanguages)),
                  child: Text(LocaleKeys.syncAdoptLanguages.tr()),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (report.missingLanguages.isNotEmpty) ...[
              _Notice(
                status: LingoDeskStatus.warning,
                title: LocaleKeys.syncMissingLanguagesTitle.tr(),
                body: LocaleKeys.syncMissingLanguagesBody.tr(
                  namedArgs: {'languages': _names(report.missingLanguages)},
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (!report.diff.hasChanges)
              _Notice(
                status: LingoDeskStatus.success,
                title: LocaleKeys.syncCleanTitle.tr(),
                body: LocaleKeys.syncCleanBody.tr(),
              )
            else ...[
              _SummaryCard(state: state),
              const SizedBox(height: 16),
              for (final entry in grouped.entries)
                SyncChangeGroup(
                  translationKey: entry.key,
                  changes: entry.value,
                  directions: state.directions,
                  decided: state.decided,
                  onChangeDirection: (id, direction) =>
                      bloc.add(ChangeDirectionSetEvent(id, direction)),
                  onKeyDirection: (direction) =>
                      bloc.add(KeyDirectionSetEvent(entry.key, direction)),
                ),
            ],
          ],
        );
      },
    );
  }

  static String _names(List<String> codes) =>
      codes.map(SupportedLanguages.nameOf).join(', ');
}

/// Which folder is being read, and when it was last reconciled.
class _FolderCard extends StatelessWidget {
  const _FolderCard({required this.state});

  final ProjectSyncReady state;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);

    return WorkspaceSurface(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          LingoDeskIcon(
            HugeIcons.strokeRoundedFolder02,
            size: 18,
            color: tokens.muted,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  LocaleKeys.syncFolderLabel.tr(),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  state.report.rootPath,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontFamily: 'Space Mono',
                    color: tokens.foreground,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Counts by kind, the bulk controls, and the undecided-conflict nudge.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.state});

  final ProjectSyncReady state;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);
    final bloc = context.read<ProjectSyncBloc>();
    final diff = state.report.diff;

    final counts = <EntryChangeKind, int>{
      for (final kind in EntryChangeKind.values) kind: diff.countOf(kind),
    };

    return WorkspaceSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            LocaleKeys.syncSummaryTitle.tr(
              namedArgs: {'count': '${diff.changes.length}'},
            ),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: tokens.foreground,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in counts.entries)
                if (entry.value > 0)
                  WorkspaceBadge(
                    label: _summaryLabel(entry.key, entry.value),
                    color: LingoDeskStatusStyle.resolve(
                      tokens,
                      SyncChangeKindBadge.statusFor(entry.key),
                    ).accent,
                  ),
            ],
          ),
          if (diff.localOnlyCount > 0) ...[
            const SizedBox(height: 10),
            Text(
              LocaleKeys.syncLocalOnly.tr(
                namedArgs: {'count': '${diff.localOnlyCount}'},
              ),
              style: theme.textTheme.bodySmall?.copyWith(color: tokens.muted),
            ),
          ],
          if (state.undecidedConflicts > 0) ...[
            const SizedBox(height: 10),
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
                  AllDirectionsSetEvent(ChangeDirection.takeIncoming),
                ),
                child: Text(LocaleKeys.syncTakeAllDisk.tr()),
              ),
              TextButton(
                onPressed: () =>
                    bloc.add(AllDirectionsSetEvent(ChangeDirection.keepLocal)),
                child: Text(LocaleKeys.syncKeepAllMine.tr()),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _summaryLabel(EntryChangeKind kind, int count) {
    final args = {'count': '$count'};
    return switch (kind) {
      EntryChangeKind.addedRemotely => LocaleKeys.syncSummaryAdded.tr(
        namedArgs: args,
      ),
      EntryChangeKind.changedRemotely => LocaleKeys.syncSummaryChanged.tr(
        namedArgs: args,
      ),
      EntryChangeKind.deletedRemotely => LocaleKeys.syncSummaryDeleted.tr(
        namedArgs: args,
      ),
      EntryChangeKind.conflict => LocaleKeys.syncSummaryConflicts.tr(
        namedArgs: args,
      ),
    };
  }
}

/// Bordered banner in one of the status hues.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.status,
    required this.title,
    required this.body,
    this.action,
  });

  final LingoDeskStatus status;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final style = LingoDeskStatusStyle.resolve(tokens, status);
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: style.fill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: style.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: style.foreground,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            body,
            style: theme.textTheme.bodySmall?.copyWith(color: style.foreground),
          ),
          if (action case final action?) ...[
            const SizedBox(height: 6),
            Align(alignment: AlignmentDirectional.centerStart, child: action),
          ],
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.isError = false});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    return Text(
      text,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: isError
            ? LingoDeskStatusStyle.resolve(tokens, LingoDeskStatus.error).accent
            : tokens.muted,
      ),
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(padding: const EdgeInsets.all(32), child: child),
  );
}
