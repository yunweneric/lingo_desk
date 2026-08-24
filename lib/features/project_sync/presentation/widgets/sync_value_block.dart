import 'package:flutter/material.dart';

import '../../../../core/localization/export.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';

/// One side of a difference: a label, the value, and whether it is the
/// side currently selected.
///
/// A null value is not the same as an empty one — "no value" means the key
/// is absent there, which is what a deletion looks like — so the two are
/// spelled differently rather than both rendering as blank.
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

    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: tokens.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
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
      ),
    );
  }
}
