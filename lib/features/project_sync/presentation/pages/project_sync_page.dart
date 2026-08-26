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

/// Past this, a two-column diff stops being a comparison and becomes two
/// paragraphs at opposite ends of the window. The extra width is given
/// back as margin rather than spent on line length.
const double _maxContentWidth = 1100;

/// The gutter that holds the report at a readable measure, shared by the
/// decision bar and the list beneath it so their edges line up.
double _gutterFor(WindowSizeClass size, BoxConstraints constraints) {
  final base = size.pagePadding;
  if (!constraints.hasBoundedWidth) {
    return base;
  }
  final slack = constraints.maxWidth - base * 2 - _maxContentWidth;
  return slack <= 0 ? base : base + slack / 2;
}

/// Reconciles an app with the project folder it was imported from.
///
/// Read first, write only on request: the scan runs on open, every
/// difference is shown with both values side by side, and nothing reaches
/// storage until Apply. Conflicts default to keeping the local value, but
/// are counted as undecided until the user actually rules on them.
///
/// Laid out in three bands, outermost first: the header says which folder
/// and carries Apply; the decision bar says what was found and moves
/// everything at once; the list below is the per-key work. The first two
/// are pinned — the controls for deciding used to sit in the scroll, and
/// scrolled away from the thing being decided.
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
        final recheck = OutlinedButton.icon(
          onPressed: state is ProjectSyncScanning
              ? null
              : () => context.read<ProjectSyncBloc>().add(
                  RefreshProjectSyncEvent(),
                ),
          icon: const LingoDeskIcon(HugeIcons.strokeRoundedRefresh, size: 16),
          label: Text(LocaleKeys.syncRecheck.tr()),
        );
        final apply = FilledButton.icon(
          onPressed: ready != null && ready.canApply
              ? () =>
                    context.read<ProjectSyncBloc>().add(ApplyProjectSyncEvent())
              : null,
          icon: const LingoDeskIcon(HugeIcons.strokeRoundedTick02, size: 16),
          label: Text(_applyLabel(ready)),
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
                    if (_appOf(state) case final app?) Crumb(app.name),
                    Crumb(LocaleKeys.syncBreadcrumb.tr()),
                  ],
                  actions: [recheck, apply],
                  // A phone wraps two buttons into two ragged rows. One
                  // full-width row of equals is the same information in
                  // less chrome, and Apply keeps the trailing position it
                  // has everywhere else.
                  compactActions: [
                    Row(
                      children: [
                        Expanded(child: recheck),
                        const SizedBox(width: 8),
                        Expanded(child: apply),
                      ],
                    ),
                  ],
                  // Which folder is being read is reference, not work: it
                  // belongs in the chrome as one line, not in a card at
                  // the top of the report competing with the changes.
                  //
                  // Taken from the app while the scan runs, so the band is
                  // the same height before and after the report lands —
                  // and so "reading the project folder" names the folder.
                  child: switch (_pathOf(state)) {
                    final path? => _FolderLine(path: path),
                    _ => null,
                  },
                ),
                if (ready != null && ready.report.diff.hasChanges)
                  _DecisionBar(state: ready),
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

  /// The folder the page is about: what the report actually read once
  /// there is one, and the app's link before that.
  static String? _pathOf(ProjectSyncState state) {
    if (state is ProjectSyncReady) {
      return state.report.rootPath;
    }
    final path = _appOf(state)?.projectPath;
    return (path ?? '').isEmpty ? null : path;
  }

  static App? _appOf(ProjectSyncState state) => switch (state) {
    ProjectSyncReady(:final app) => app,
    ProjectSyncScanning(:final app) => app,
    ProjectSyncFailed(:final app) => app,
    ProjectSyncApplied(:final app) => app,
    _ => null,
  };
}

/// The linked folder, as one line in the header band.
class _FolderLine extends StatelessWidget {
  const _FolderLine({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);

    return Row(
      children: [
        LingoDeskIcon(
          HugeIcons.strokeRoundedFolder02,
          size: 16,
          color: tokens.muted,
        ),
        const SizedBox(width: 8),
        Text(
          LocaleKeys.syncFolderLabel.tr(),
          style: theme.textTheme.bodySmall?.copyWith(
            color: tokens.muted,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Tooltip(
            message: path,
            // A long path's useful half is its tail — the folder, not the
            // volume it happens to live on. Scrolled to the end rather
            // than ellipsised, so the head is still reachable and the
            // string is never rewritten to make it fit.
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Text(
                path,
                maxLines: 1,
                softWrap: false,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'Space Mono',
                  color: tokens.foreground,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// What the scan found, and the two controls that move all of it at once.
///
/// Pinned under the header rather than sitting in the list: it is the
/// running total for every decision below, and a total that scrolls out of
/// sight is a total nobody reads.
class _DecisionBar extends StatelessWidget {
  const _DecisionBar({required this.state});

  final ProjectSyncReady state;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);
    final bloc = context.read<ProjectSyncBloc>();
    final diff = state.report.diff;
    final undecided = state.undecidedConflicts;

    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          LocaleKeys.syncSummaryTitle.tr(
            namedArgs: {'count': '${diff.changes.length}'},
          ),
          style: theme.textTheme.labelLarge?.copyWith(color: tokens.foreground),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final kind in EntryChangeKind.values)
              if (diff.countOf(kind) > 0)
                WorkspaceBadge(
                  label: _summaryLabel(kind, diff.countOf(kind)),
                  color: LingoDeskStatusStyle.resolve(
                    tokens,
                    SyncChangeKindBadge.statusFor(kind),
                  ).accent,
                ),
          ],
        ),
      ],
    );

    // Wrapped, not clipped: these two labels are the longest strings the
    // bar carries and they grow in translation.
    final shortcuts = Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.end,
      children: [
        OutlinedButton(
          onPressed: () =>
              bloc.add(AllDirectionsSetEvent(ChangeDirection.takeIncoming)),
          child: Text(LocaleKeys.syncTakeAllDisk.tr()),
        ),
        OutlinedButton(
          onPressed: () =>
              bloc.add(AllDirectionsSetEvent(ChangeDirection.keepLocal)),
          child: Text(LocaleKeys.syncKeepAllMine.tr()),
        ),
      ],
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.card,
        border: Border(bottom: BorderSide(color: tokens.border)),
      ),
      child: ResponsiveBuilder(
        builder: (context, size, constraints) {
          final gutter = _gutterFor(size, constraints);
          final isNarrow = size.isBelow(WindowSizeClass.expanded);

          return Padding(
            padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isNarrow) ...[
                  summary,
                  const SizedBox(height: 10),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: shortcuts,
                  ),
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: summary),
                      const SizedBox(width: 16),
                      // Capped, not flexed: a `Flexible` next to an
                      // `Expanded` would split the bar in half however
                      // narrow the buttons are, and the badges need the
                      // room more than the whitespace does.
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth / 2,
                        ),
                        child: shortcuts,
                      ),
                    ],
                  ),
                if (undecided > 0) ...[
                  const SizedBox(height: 10),
                  _UndecidedLine(count: undecided),
                ],
              ],
            ),
          );
        },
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

/// The one thing on the page that blocks a confident Apply, said in the
/// error hue on its own tinted line so it is not read as another count.
class _UndecidedLine extends StatelessWidget {
  const _UndecidedLine({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final style = LingoDeskStatusStyle.of(context, LingoDeskStatus.error);
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: style.fill,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: style.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LingoDeskIcon(
            HugeIcons.strokeRoundedAlertCircle,
            size: 15,
            color: style.accent,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              LocaleKeys.syncUndecided.tr(namedArgs: {'count': '$count'}),
              style: theme.textTheme.bodySmall?.copyWith(
                color: style.accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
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

    final notices = <Widget>[
      if (report.isFirstSync)
        _Notice(
          status: LingoDeskStatus.info,
          title: LocaleKeys.syncFirstRunTitle.tr(),
          body: LocaleKeys.syncFirstRunBody.tr(),
        ),
      if (report.newLanguages.isNotEmpty)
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
      if (report.missingLanguages.isNotEmpty)
        _Notice(
          status: LingoDeskStatus.warning,
          title: LocaleKeys.syncMissingLanguagesTitle.tr(),
          body: LocaleKeys.syncMissingLanguagesBody.tr(
            namedArgs: {'languages': _names(report.missingLanguages)},
          ),
        ),
    ];

    // Nothing to reconcile and nothing to warn about is a state, not a
    // banner. It gets the pane rather than a strip at the top of an
    // otherwise empty scroll.
    if (!report.diff.hasChanges && notices.isEmpty) {
      return _Centered(
        child: _CleanState(localOnlyCount: report.diff.localOnlyCount),
      );
    }

    return ResponsiveBuilder(
      builder: (context, size, constraints) {
        final gutter = _gutterFor(size, constraints);

        return ListView(
          padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 28),
          children: [
            for (final notice in notices) ...[
              notice,
              const SizedBox(height: 12),
            ],
            if (!report.diff.hasChanges)
              _Notice(
                status: LingoDeskStatus.success,
                title: LocaleKeys.syncCleanTitle.tr(),
                body: LocaleKeys.syncCleanBody.tr(),
              )
            else ...[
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
            // Nothing here is decided or applied — it is what a write in
            // the other direction would carry — so it closes the report
            // rather than opening it.
            if (report.diff.localOnlyCount > 0) ...[
              const SizedBox(height: 4),
              _Footnote(
                text: LocaleKeys.syncLocalOnly.tr(
                  namedArgs: {'count': '${report.diff.localOnlyCount}'},
                ),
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

/// The folder and the app agree — said in the middle of the pane, with the
/// one caveat that can still be true underneath it.
class _CleanState extends StatelessWidget {
  const _CleanState({required this.localOnlyCount});

  final int localOnlyCount;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final style = LingoDeskStatusStyle.of(context, LingoDeskStatus.success);
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: style.fill,
            shape: BoxShape.circle,
            border: Border.all(color: style.border),
          ),
          child: Center(
            child: LingoDeskIcon(
              HugeIcons.strokeRoundedCheckmarkCircle02,
              size: 26,
              color: style.accent,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          LocaleKeys.syncCleanTitle.tr(),
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: tokens.foreground,
          ),
        ),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Text(
            LocaleKeys.syncCleanBody.tr(),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: tokens.muted),
          ),
        ),
        if (localOnlyCount > 0) ...[
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: _Footnote(
              text: LocaleKeys.syncLocalOnly.tr(
                namedArgs: {'count': '$localOnlyCount'},
              ),
              align: TextAlign.center,
            ),
          ),
        ],
      ],
    );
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
    final style = LingoDeskStatusStyle.of(context, status);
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

/// Quiet closing note: true, worth knowing, not part of the decision.
class _Footnote extends StatelessWidget {
  const _Footnote({required this.text, this.align = TextAlign.start});

  final String text;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);

    return Text(
      text,
      textAlign: align,
      style: Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(color: tokens.muted),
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

/// Centres [child] in the pane, and lets it scroll when the pane is
/// shorter than it is — an empty state on a short window still has to be
/// reachable.
class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            // Minus the padding, so the box is the room actually left.
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - 64).clamp(0, double.infinity),
            ),
            child: Center(child: child),
          ),
        );
      },
    );
  }
}
