import 'package:flutter/material.dart';

import '../../../../core/constants/languages.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/responsive/breakpoints.dart';
import '../../../../core/sync/export.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import 'sync_change_kind_badge.dart';
import 'sync_value_block.dart';

/// Every difference under one translation key.
///
/// Grouped by key rather than listed cell by cell because a key is what
/// the user recognises: "nav.home changed in two locales" reads, where two
/// unrelated rows do not.
///
/// The card is banded: the key sits on the page colour with a rule under
/// it, the cells on the card colour beneath. A report is a long stack of
/// these, and without the band every key ran into the one above it.
class SyncChangeGroup extends StatelessWidget {
  const SyncChangeGroup({
    super.key,
    required this.translationKey,
    required this.changes,
    required this.directions,
    required this.decided,
    required this.onChangeDirection,
    this.onKeyDirection,
    this.incomingLabel,
  });

  final String translationKey;
  final List<EntryChange> changes;
  final Map<String, ChangeDirection> directions;
  final Set<String> decided;
  final void Function(String changeId, ChangeDirection direction)
  onChangeDirection;

  /// Bulk control for the whole key. Omitted when the caller does not
  /// offer one.
  final void Function(ChangeDirection direction)? onKeyDirection;

  /// What the incoming side is called — "On disk" for a project sync,
  /// "In cloud" for a pull. The widget is otherwise identical, so the
  /// label is the only thing worth parameterising.
  final String? incomingLabel;

  bool get _hasUndecidedConflict => changes.any(
    (change) => change.needsDecision && !decided.contains(change.id),
  );

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final needsAttention = _hasUndecidedConflict;
    final borderColor = needsAttention
        ? LingoDeskStatusStyle.resolve(tokens, LingoDeskStatus.error).border
        : tokens.border;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _GroupHeader(
            translationKey: translationKey,
            needsAttention: needsAttention,
            borderColor: borderColor,
            // Only worth offering a shortcut when there is more than one
            // cell to move at once.
            onKeyDirection: changes.length > 1 ? onKeyDirection : null,
          ),
          const SizedBox(height: 8),
          for (final change in changes)
            _CellRow(
              change: change,
              direction: directions[change.id] ?? change.defaultDirection,
              incomingLabel: incomingLabel ?? LocaleKeys.syncValueOnDisk.tr(),
              onDirection: (direction) =>
                  onChangeDirection(change.id, direction),
            ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

/// The key, its conflict marker, and the whole-key shortcuts.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.translationKey,
    required this.needsAttention,
    required this.borderColor,
    required this.onKeyDirection,
  });

  final String translationKey;
  final bool needsAttention;
  final Color borderColor;
  final void Function(ChangeDirection direction)? onKeyDirection;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);
    final bulk = onKeyDirection;

    final keyLine = Row(
      children: [
        if (needsAttention) ...[
          // A dot rather than another pill: the cells below already name
          // the conflict, this only has to make the card findable while
          // scrolling past forty of them.
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: LingoDeskStatusStyle.resolve(
                tokens,
                LingoDeskStatus.error,
              ).accent,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 9),
        ],
        Flexible(
          child: Text(
            translationKey,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontFamily: 'Space Mono',
              fontWeight: FontWeight.w700,
              color: tokens.foreground,
            ),
          ),
        ),
      ],
    );

    // Wrapped rather than laid in a fixed row: "Use disk" and "Keep mine"
    // are two words in English and rather more in German, and a clipped
    // shortcut is worse than one on its own line.
    final shortcuts = bulk == null
        ? null
        : Wrap(
            alignment: WrapAlignment.end,
            children: [
              TextButton(
                onPressed: () => bulk(ChangeDirection.takeIncoming),
                child: Text(LocaleKeys.syncTakeDisk.tr()),
              ),
              TextButton(
                onPressed: () => bulk(ChangeDirection.keepLocal),
                child: Text(LocaleKeys.syncKeepMine.tr()),
              ),
            ],
          );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.background,
        border: Border(bottom: BorderSide(color: borderColor)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, 10, shortcuts == null ? 14 : 6, 10),
        child: ResponsiveBuilder(
          builder: (context, size, constraints) {
            if (shortcuts == null) {
              return keyLine;
            }
            // Two buttons and a dotted key path do not share a phone's
            // width; below a tablet the shortcuts drop under the key
            // rather than squeezing it to three characters and an
            // ellipsis.
            if (size.isBelow(WindowSizeClass.medium)) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: keyLine,
                  ),
                  shortcuts,
                ],
              );
            }
            // Capped rather than flexed: a `Flexible` beside an
            // `Expanded` splits the row in half whatever the buttons
            // actually measure, which squeezes the key for no reason. A
            // ceiling lets the shortcuts take what they need, wrap if the
            // labels are long, and leave the rest to the key.
            return Row(
              children: [
                Expanded(child: keyLine),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth / 2,
                  ),
                  child: shortcuts,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CellRow extends StatelessWidget {
  const _CellRow({
    required this.change,
    required this.direction,
    required this.incomingLabel,
    required this.onDirection,
  });

  final EntryChange change;
  final ChangeDirection direction;
  final String incomingLabel;
  final ValueChanged<ChangeDirection> onDirection;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);

    final incoming = SyncValueBlock(
      label: incomingLabel,
      value: change.incomingValue,
      isSelected: direction == ChangeDirection.takeIncoming,
      onTap: () => onDirection(ChangeDirection.takeIncoming),
    );
    final local = SyncValueBlock(
      label: LocaleKeys.syncValueInApp.tr(),
      value: change.localValue,
      isSelected: direction == ChangeDirection.keepLocal,
      onTap: () => onDirection(ChangeDirection.keepLocal),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  '${SupportedLanguages.flagOf(change.language)}  '
                  '${SupportedLanguages.nameOf(change.language)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SyncChangeKindBadge(kind: change.kind),
            ],
          ),
          const SizedBox(height: 6),
          ResponsiveBuilder(
            builder: (context, size, _) {
              // Two columns of sentence-length translation text do not
              // survive a phone. Below a tablet the sides stack, incoming
              // first, so the reading order still matches the labels.
              if (size.isBelow(WindowSizeClass.medium)) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [incoming, const SizedBox(height: 8), local],
                );
              }

              // [IntrinsicHeight] is what makes `stretch` legal here. The
              // group is laid out inside a ListView, so the row's incoming
              // height is unbounded — stretching against it would hand
              // each block an infinite tight height, and neither would
              // ever be sized ("RenderBox was not laid out"). Measuring
              // first gives the cross axis a real number, and the two
              // blocks end up the same height whichever value is longer.
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: incoming),
                    const SizedBox(width: 8),
                    Expanded(child: local),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
