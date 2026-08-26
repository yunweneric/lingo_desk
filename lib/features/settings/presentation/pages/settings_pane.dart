import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import '../../../../core/responsive/touch.dart';
import '../../../../core/responsive/breakpoints.dart';
import '../../../../core/theme/lingo_desk_motion.dart';
import '../../../../core/theme/lingo_desk_theme.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../../core/widgets/app_shell.dart';
import '../../../../core/widgets/lingo_desk_icon.dart';
import '../../../../core/widgets/workspace_page_header.dart';
import '../../../../core/localization/export.dart';

/// Shared chassis for the settings panes.
///
/// Each pane is its own sidebar item and its own route, so the thing that
/// used to be a tab bar is now the rail. What is left to share is the
/// chrome: the breadcrumb band, the gutters, and the scroll.
class SettingsPane extends StatelessWidget {
  const SettingsPane({
    super.key,
    required this.title,
    required this.builder,
    this.listenable,
    this.actions = const [],
  });

  /// Last breadcrumb segment, and the name of the sidebar item that leads
  /// here.
  final String title;

  /// The controller(s) this pane reads; the body rebuilds when they
  /// notify, since most settings write straight through rather than
  /// round-trip through a bloc. Null for a pane that watches a bloc of its
  /// own and does its own rebuilding.
  final Listenable? listenable;

  /// Buttons for the header band, for a pane that has an action of its
  /// own — adding an API key, say. Most panes have none.
  final List<Widget> actions;

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);

    return ColoredBox(
      color: tokens.background,
      child: SafeArea(
        child: Column(
          children: [
            WorkspacePageHeader(
              breadcrumb: [
                Crumb.workspace,
                Crumb(LocaleKeys.navSettings.tr()),
                Crumb(title),
              ],
              actions: actions,
            ),
            Expanded(
              child: ResponsiveBuilder(
                builder: (context, size, _) {
                  final body = _Body(listenable: listenable, builder: builder);

                  // A phone has no width to give away, so the panes stay a
                  // scrolling row above the content. Anything wider gets
                  // the list beside it, where the whole set is readable at
                  // once and the eye does not have to scan sideways to
                  // find out what else exists.
                  if (size.isBelow(WindowSizeClass.medium)) {
                    return Column(
                      children: [
                        const SettingsPaneSwitcher(),
                        Expanded(child: body),
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SettingsPaneRail(),
                      Expanded(child: body),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The settings panes as a vertical list beside their content.
///
/// Same source and same rows as [SettingsPaneSwitcher] — only the axis
/// differs — so a pane added to [kSettingsPanes] appears in both without a
/// second list to keep in step.
class SettingsPaneRail extends StatelessWidget {
  const SettingsPaneRail({super.key});

  /// Wide enough for the longest label without wrapping, narrow enough
  /// that the pane it introduces still gets the page.
  static const double width = 208;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final location = GoRouterState.of(context).uri.path;

    return SizedBox(
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.background,
          border: Border(right: BorderSide(color: tokens.border)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final pane in kSettingsPanes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: _PanePill(
                    destination: pane,
                    selected: pane.isActive(location),
                    // Full width, so the whole row is the target and the
                    // labels line up as a list rather than a ragged edge.
                    stretch: true,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The scrolling body, wrapped in a [ListenableBuilder] only when the pane
/// brought something to listen to.
class _Body extends StatelessWidget {
  const _Body({required this.listenable, required this.builder});

  final Listenable? listenable;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final source = listenable;
    if (source == null) {
      return _scroller(context);
    }
    return ListenableBuilder(
      listenable: source,
      builder: (context, _) => _scroller(context),
    );
  }

  Widget _scroller(BuildContext context) {
    return ResponsiveBuilder(
      builder: (context, size, constraints) {
        final horizontal = size.pagePadding;

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(horizontal, 20, horizontal, 28),
          child: SizedBox(width: double.infinity, child: builder(context)),
        );
      },
    );
  }
}

/// Moves between the settings panes when the sidebar isn't there to.
///
/// Reads [kSettingsPanes], the single list of panes, so adding one shows
/// up here without a second place to remember.
class SettingsPaneSwitcher extends StatelessWidget {
  const SettingsPaneSwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    const panes = kSettingsPanes;
    final location = GoRouterState.of(context).uri.path;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.background,
        border: Border(bottom: BorderSide(color: tokens.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            for (final pane in panes)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _PanePill(
                  destination: pane,
                  selected: pane.isActive(location),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PanePill extends StatelessWidget {
  const _PanePill({
    required this.destination,
    required this.selected,
    this.stretch = false,
  });

  final AppDestination destination;
  final bool selected;

  /// Fill the available width instead of hugging the label — what the
  /// vertical rail wants, and what a horizontal row must not do.
  final bool stretch;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final foreground = selected ? tokens.foreground : tokens.muted;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: selected ? null : () => destination.onTap(context),
        borderRadius: BorderRadius.circular(LingoDeskTheme.radius),
        child: AnimatedContainer(
          duration: LingoDeskMotion.fast,
          curve: LingoDeskMotion.curve,
          height: kTouchTarget,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? tokens.active : Colors.transparent,
            borderRadius: BorderRadius.circular(LingoDeskTheme.radius),
            border: Border.all(
              color: selected ? tokens.border : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: stretch ? MainAxisSize.max : MainAxisSize.min,
            children: [
              LingoDeskIcon(destination.icon, size: 17, color: foreground),
              const SizedBox(width: 8),
              // In the rail the row is a fixed width, so a long label in a
              // wordier locale has to fold rather than overflow. In the
              // horizontal row it must stay unbounded or every pill would
              // stretch to fill the viewport.
              if (stretch)
                Expanded(
                  child: Text(
                    destination.labelKey.tr(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.labelLarge?.copyWith(color: foreground),
                  ),
                )
              else
                Text(
                  destination.labelKey.tr(),
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(color: foreground),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
