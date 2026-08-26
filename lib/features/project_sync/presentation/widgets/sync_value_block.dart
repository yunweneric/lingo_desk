import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/localization/export.dart';
import '../../../../core/theme/lingo_desk_motion.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../../core/widgets/lingo_desk_icon.dart';

/// One side of a difference: a label, the value, and whether it is the
/// side currently selected.
///
/// A null value is not the same as an empty one — "no value" means the key
/// is absent there, which is what a deletion looks like — so the two are
/// spelled differently rather than both rendering as blank.
///
/// Sizes itself to its parent: the caller decides whether the two sides
/// sit in a row or stack, so this must not claim a flex of its own.
class SyncValueBlock extends StatelessWidget {
  const SyncValueBlock({
    super.key,
    required this.label,
    required this.value,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final String? value;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);
    final text = value;
    final isPlaceholder = text == null || text.trim().isEmpty;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: LingoDeskMotion.fast,
        curve: LingoDeskMotion.curve,
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
        decoration: BoxDecoration(
          color: isSelected ? tokens.brandFill : tokens.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? tokens.brandFillBorder : tokens.border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isSelected ? tokens.accent : tokens.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                // Half a pixel of extra border is not something anyone
                // reads. The tick is what actually says "this side wins",
                // and it holds its space either way so the label does not
                // shift when the choice changes.
                SizedBox(
                  width: 16,
                  child: isSelected
                      ? LingoDeskIcon(
                          HugeIcons.strokeRoundedCheckmarkCircle02,
                          size: 14,
                          color: tokens.accent,
                        )
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              isPlaceholder
                  ? (text == null
                        ? LocaleKeys.syncValueAbsent.tr()
                        : LocaleKeys.syncValueEmpty.tr())
                  : text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: isPlaceholder ? tokens.muted : tokens.foreground,
                fontStyle: isPlaceholder ? FontStyle.italic : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
