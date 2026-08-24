import 'package:flutter/material.dart';

import '../../../../core/constants/languages.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/sync/export.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import 'sync_change_kind_badge.dart';
import 'sync_value_block.dart';

/// Every difference under one translation key.
///
/// Grouped by key rather than listed cell by cell because a key is what
/// the user recognises: "nav.home changed in two locales" reads, where two
/// unrelated rows do not.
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
    final theme = Theme.of(context);
    final needsAttention = _hasUndecidedConflict;
    final bulk = onKeyDirection;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: needsAttention
              ? LingoDeskStatusStyle.resolve(
                  tokens,
                  LingoDeskStatus.error,
                ).border
              : tokens.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    translationKey,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFamily: 'Space Mono',
                      fontWeight: FontWeight.w700,
                      color: tokens.foreground,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Only worth offering a shortcut when there is more than
                // one cell to move at once.
                if (changes.length > 1 && bulk != null) ...[
                  TextButton(
                    onPressed: () => bulk(ChangeDirection.takeIncoming),
                    child: Text(LocaleKeys.syncTakeDisk.tr()),
                  ),
                  TextButton(
                    onPressed: () => bulk(ChangeDirection.keepLocal),
                    child: Text(LocaleKeys.syncKeepMine.tr()),
                  ),
                ],
              ],
            ),
          ),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${SupportedLanguages.flagOf(change.language)}  '
                '${SupportedLanguages.nameOf(change.language)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: tokens.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              SyncChangeKindBadge(kind: change.kind),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SyncValueBlock(
                label: incomingLabel,
                value: change.incomingValue,
                isSelected: direction == ChangeDirection.takeIncoming,
                onTap: () => onDirection(ChangeDirection.takeIncoming),
              ),
              const SizedBox(width: 8),
              SyncValueBlock(
                label: LocaleKeys.syncValueInApp.tr(),
                value: change.localValue,
                isSelected: direction == ChangeDirection.keepLocal,
                onTap: () => onDirection(ChangeDirection.keepLocal),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
