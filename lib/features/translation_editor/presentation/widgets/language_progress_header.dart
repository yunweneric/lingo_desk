import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/constants/languages.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/preferences/app_preferences.dart';
import '../../../../core/responsive/breakpoints.dart';
import '../../../../core/responsive/touch.dart';
import '../../../../core/theme/lingo_desk_motion.dart';
import '../../../../core/theme/lingo_desk_theme.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../../core/widgets/lingo_desk_animations.dart';
import '../../../../core/widgets/lingo_desk_icon.dart';
import '../../../../core/widgets/workspace_card.dart';
import '../bloc/translation_editor_bloc.dart';
import '../bloc/translation_editor_event.dart';
import '../bloc/translation_editor_state.dart';
import '../../../../core/localization/export.dart';

/// How much room one language gets, chosen by how many there are.
///
/// Eighteen tiles built for four is what made this band unreadable: the
/// same three-line card that reads well at four repeats into a wall at
/// eighteen. The tile earns its detail back as the count falls.
enum _Density {
  /// Up to four: room for the language's actual name, not just its code.
  comfortable,

  /// Five to ten: flag, code, bar and what is left to do.
  standard,

  /// More than ten: two lines and a hairline bar. The missing count moves
  /// into the tooltip — at this many, the shape of the row is the
  /// information and the numbers are the detail.
  dense,
}

_Density _densityFor(int count) {
  if (count <= 4) {
    return _Density.comfortable;
  }
  return count <= 10 ? _Density.standard : _Density.dense;
}

/// Narrowest a tile may be, and the most that may share a row.
///
/// The column cap is what keeps four languages from stretching into four
/// billboards on a wide window, and what lets eighteen pack tightly
/// instead of running six rows deep.
({double minWidth, int maxColumns}) _metricsFor(_Density density) {
  return switch (density) {
    _Density.comfortable => (minWidth: 240, maxColumns: 4),
    _Density.standard => (minWidth: 186, maxColumns: 6),
    _Density.dense => (minWidth: 132, maxColumns: 9),
  };
}

/// Real-time completion for every target language, in a band that opens
/// and closes.
///
/// Closed it is one line: overall coverage, the key and missing totals,
/// and how many languages are folded away. Open it is the grid. The
/// choice is remembered, so a workspace with eighteen locales does not
/// hand three quarters of the window to the header on every visit.
class LanguageProgressHeader extends StatefulWidget {
  const LanguageProgressHeader({super.key, required this.state});

  final TranslationEditorLoaded state;

  @override
  State<LanguageProgressHeader> createState() => _LanguageProgressHeaderState();
}

class _LanguageProgressHeaderState extends State<LanguageProgressHeader> {
  final _preferences = getIt<AppPreferences>();

  late bool _expanded;

  @override
  void initState() {
    super.initState();
    // Nothing stored means this is the first visit: open the band when it
    // costs a row or two, closed when it would cost half the window.
    _expanded =
        _preferences.editorLanguagesExpanded ??
        widget.state.app.targetLanguages.length <= 10;
  }

  void _toggle() {
    setState(() => _expanded = !_expanded);
    _preferences.setEditorLanguagesExpanded(_expanded);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final state = widget.state;
    final languages = state.app.targetLanguages;
    final density = _densityFor(languages.length);

    return Container(
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(LingoDeskTheme.radius),
        border: Border.all(color: tokens.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SummaryBar(
            state: state,
            expanded: _expanded,
            onToggle: _toggle,
            tokens: tokens,
          ),
          // Closed, the grid is gone rather than scrolled past: it is a
          // reference block, and the grid below is the work.
          AnimatedSize(
            duration: LingoDeskMotion.standard,
            curve: LingoDeskMotion.curve,
            alignment: Alignment.topCenter,
            child: !_expanded
                ? const SizedBox(width: double.infinity)
                : _LanguageGrid(
                    state: state,
                    density: density,
                    tokens: tokens,
                  ),
          ),
        ],
      ),
    );
  }
}

/// The line that is always there: what the band would say if it never
/// opened.
///
/// The three totals used to sit in the toolbar over the grid, beside the
/// search field. They are facts about the app rather than controls for
/// the grid, and moving them here is half of what un-crowded this page.
class _SummaryBar extends StatelessWidget {
  const _SummaryBar({
    required this.state,
    required this.expanded,
    required this.onToggle,
    required this.tokens,
  });

  final TranslationEditorLoaded state;
  final bool expanded;
  final VoidCallback onToggle;
  final LingoDeskTokens tokens;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final languages = state.app.targetLanguages;
    final totalCells = state.entries.length * languages.length;
    final progress = totalCells == 0
        ? 0.0
        : (totalCells - state.totalMissing) / totalCells;

    final bar = WorkspaceProgressBar(
      value: progress,
      isComplete: state.totalMissing == 0,
      minHeight: 6,
      backgroundColor: tokens.active,
    );

    return ResponsiveBuilder(
      builder: (context, size, _) {
        final isCompact = size.isCompact;

        return InkWell(
          onTap: onToggle,
          child: Padding(
            padding: EdgeInsets.fromLTRB(isCompact ? 12 : 16, 12, 12, 12),
            child: Row(
              children: [
                AnimatedRotation(
                  turns: expanded ? 0.25 : 0,
                  duration: LingoDeskMotion.fast,
                  curve: LingoDeskMotion.curve,
                  child: LingoDeskIcon(
                    HugeIcons.strokeRoundedArrowRight01,
                    size: 18,
                    color: tokens.muted,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    LocaleKeys.appsTableColLanguages.tr(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(fontSize: 13),
                  ),
                ),
                const SizedBox(width: 8),
                _CountPill(
                  label: '${languages.length}',
                  tokens: tokens,
                ),
                // A phone has room for the count and the chevron, and for
                // nothing else on this line.
                if (!isCompact) ...[
                  const SizedBox(width: 18),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(child: bar),
                        const SizedBox(width: 10),
                        AnimatedCountText(
                          value: progress * 100,
                          suffix: '%',
                          style: LingoDeskTheme.codeStyle.copyWith(
                            color: tokens.foreground,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(width: 6),
                        // Flexible so a long translation of "overall
                        // coverage" — or a large text scale — eats into
                        // the bar and then ellipsizes, rather than
                        // pushing the readouts off the end of the band.
                        Flexible(
                          child: Text(
                            LocaleKeys.appsSummaryOverallCoverage.tr(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: tokens.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 18),
                ] else
                  const Spacer(),
                // A phone fits one number beside the title; the keys total
                // is the one that can wait for the band to open.
                if (!isCompact) ...[
                  _Readout(
                    value: '${state.entries.length}',
                    label: LocaleKeys.dashboardStatKeys.tr(),
                    tokens: tokens,
                  ),
                  const SizedBox(width: 16),
                ],
                _Readout(
                  value: '${state.totalMissing}',
                  label: LocaleKeys.dashboardMetricMissing.tr(),
                  tokens: tokens,
                  emphasize: state.totalMissing > 0,
                ),
                const SizedBox(width: 4),
                // The whole bar toggles, but a chevron alone is what people
                // reach for, and it is what a screen reader can name.
                IconButton(
                  onPressed: onToggle,
                  // Trimmed from the 48px default: on a phone this shares
                  // the line with the title and the missing count.
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 36,
                    height: 36,
                  ),
                  padding: EdgeInsets.zero,
                  tooltip: expanded
                      ? LocaleKeys.appsTableHideLanguages.tr()
                      : LocaleKeys.appsTableShowLanguages.tr(),
                  icon: LingoDeskIcon(
                    expanded
                        ? HugeIcons.strokeRoundedArrowUp01
                        : HugeIcons.strokeRoundedArrowDown01,
                    size: 18,
                    color: tokens.muted,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// One number over its name, for the totals in the summary bar.
class _Readout extends StatelessWidget {
  const _Readout({
    required this.value,
    required this.label,
    required this.tokens,
    this.emphasize = false,
  });

  final String value;
  final String label;
  final LingoDeskTokens tokens;

  /// Draws the number in the foreground rather than muted — used for a
  /// missing count that is not yet zero.
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: LingoDeskTheme.codeStyle.copyWith(
            color: emphasize ? tokens.foreground : tokens.muted,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label.toLowerCase(),
          style: theme.textTheme.bodySmall?.copyWith(color: tokens.muted),
        ),
      ],
    );
  }
}

/// The language count beside the band's title.
class _CountPill extends StatelessWidget {
  const _CountPill({required this.label, required this.tokens});

  final String label;
  final LingoDeskTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: tokens.active,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: tokens.border),
      ),
      child: Text(
        label,
        style: LingoDeskTheme.codeStyle.copyWith(
          color: tokens.muted,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// The tiles themselves, laid out for the number of them there are.
class _LanguageGrid extends StatelessWidget {
  const _LanguageGrid({
    required this.state,
    required this.density,
    required this.tokens,
  });

  final TranslationEditorLoaded state;
  final _Density density;
  final LingoDeskTokens tokens;

  @override
  Widget build(BuildContext context) {
    final languages = state.app.targetLanguages;
    final metrics = _metricsFor(density);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: 1, color: tokens.border),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 10.0;
              // Fit whole tiles and let them share the row out evenly,
              // but never spread fewer languages than there are: three
              // locales become three wide tiles, not three narrow ones
              // with a hole beside them.
              final fits =
                  ((constraints.maxWidth + spacing) /
                          (metrics.minWidth + spacing))
                      .floor();
              final columns = math.max(
                1,
                math.min(
                  math.min(fits, metrics.maxColumns),
                  languages.length,
                ),
              );
              final tileWidth =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;

              // Eighteen locales one column wide on a phone is a band
              // taller than the window, with the grid it describes pushed
              // off the bottom. Past a third of the window the tiles
              // scroll among themselves instead.
              final maxHeight = (MediaQuery.sizeOf(context).height * 0.38)
                  .clamp(160.0, 420.0);

              return ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: [
                      for (var index = 0; index < languages.length; index++)
                        FadeSlideIn.staggered(
                          // Eighteen tiles at the full step would still be
                          // arriving after the grid below has settled.
                          index: math.min(index, 6),
                          child: SizedBox(
                            width: tileWidth,
                            child: _LanguageProgressTile(
                              language: languages[index],
                              density: density,
                              progress: state.completionFor(languages[index]),
                              missing: state.missingCountFor(
                                languages[index],
                              ),
                              translatable: state.translatableMissingFor(
                                languages[index],
                              ),
                              isBusy: state.aiJob != null,
                              tokens: tokens,
                        ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Side of the per-language AI button.
///
/// A thumb needs the full target and a pointer would rather the tile
/// stayed compact — but a 48px square inside a 132px dense tile leaves
/// the flag, the code and the percentage fighting over what is left, so
/// dense settles for the pointer-sized target plus a little.
double _aiButtonSideFor(_Density density) {
  if (!isTouchPlatform) {
    return 22;
  }
  return density == _Density.dense ? kPointerTarget : kTouchTarget;
}

class _LanguageProgressTile extends StatelessWidget {
  const _LanguageProgressTile({
    required this.language,
    required this.density,
    required this.progress,
    required this.missing,
    required this.translatable,
    required this.isBusy,
    required this.tokens,
  });

  final String language;
  final _Density density;
  final double progress;
  final int missing;

  /// Missing cells the AI could actually fill — the rest have no source
  /// text, so offering to translate them would promise something false.
  final int translatable;

  /// A pass is already running; a second one would fight it for the grid.
  final bool isBusy;

  final LingoDeskTokens tokens;

  @override
  Widget build(BuildContext context) {
    final isDense = density == _Density.dense;
    final statusLine = missing == 0
        ? LocaleKeys.appsStatusComplete.tr()
        : LocaleKeys.commonMissingCount.plural(missing);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isDense ? 10 : 12,
        vertical: isDense ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: tokens.active,
        borderRadius: BorderRadius.circular(isDense ? 10 : 12),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _titleRow(context),
          SizedBox(height: isDense ? 7 : 8),
          _bar(statusLine, isDense: isDense),
          // Dense drops the line and keeps the fact: the tooltip below
          // carries it for the one language being pointed at.
          if (!isDense) ...[
            const SizedBox(height: 6),
            AnimatedSwitcher(
              duration: LingoDeskMotion.standard,
              switchInCurve: LingoDeskMotion.curve,
              child: Text(
                statusLine,
                key: ValueKey<bool>(missing == 0),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: missing == 0 ? LingoDeskColors.complete : tokens.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The fill, and — where the tile is too small to spell it out — the
  /// count it stands for.
  ///
  /// The tooltip goes here rather than around the whole tile because the
  /// title row holds the AI button, which carries a tooltip of its own,
  /// and two nested tooltips both fire on hover. The padding is what
  /// makes a 5px bar a hoverable target.
  Widget _bar(String statusLine, {required bool isDense}) {
    final bar = WorkspaceProgressBar(
      value: progress,
      isComplete: missing == 0,
      minHeight: isDense ? 5 : 6,
      backgroundColor: tokens.card,
    );
    if (!isDense) {
      return bar;
    }
    return Tooltip(
      message: '${SupportedLanguages.nameOf(language)} · $statusLine',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: bar,
      ),
    );
  }

  /// Flag, name and percentage — the line that changes most with density.
  Widget _titleRow(BuildContext context) {
    final showName = density == _Density.comfortable;
    final aiButtonSide = _aiButtonSideFor(density);

    return Row(
      children: [
        Text(
          '${SupportedLanguages.flagOf(language)} ',
          style: const TextStyle(fontSize: 13),
        ),
        // Roomy tiles say which language this is in words, and keep the
        // code beside it because the code is what the files are named.
        if (showName)
          Flexible(
            child: Text(
              SupportedLanguages.nameOf(language),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(fontSize: 13),
            ),
          ),
        if (showName) const SizedBox(width: 6),
        // Flexible even though a language code is two letters: a wide
        // face, a large text scale or a nine-column row can all make
        // those two letters wider than the space left for them, and the
        // tile has to bend rather than overflow.
        Flexible(
          child: Text(
            language.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: LingoDeskTheme.codeStyle.copyWith(
              color: showName ? tokens.muted : tokens.foreground,
              fontSize: 12,
            ),
          ),
        ),
        const Spacer(),
        if (translatable > 0 && !isBusy)
          Padding(
            padding: const EdgeInsets.only(right: 2),
            child: SizedBox.square(
              // 22px is a pointer's target, not a thumb's.
              dimension: aiButtonSide,
              child: IconButton(
                tooltip: LocaleKeys.editorAiTranslateMissing.plural(
                  translatable,
                ),
                padding: EdgeInsets.zero,
                constraints: BoxConstraints.tightFor(
                  width: aiButtonSide,
                  height: aiButtonSide,
                ),
                onPressed: () => context.read<TranslationEditorBloc>().add(
                  AiTranslateEvent([language]),
                ),
                icon: LingoDeskIcon(
                  HugeIcons.strokeRoundedSparkles,
                  size: 14,
                  color: tokens.accent,
                ),
              ),
            ),
          ),
        AnimatedCountText(
          value: progress * 100,
          suffix: '%',
          style: LingoDeskTheme.codeStyle.copyWith(
            color: tokens.muted,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}
