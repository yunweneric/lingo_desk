import 'package:flutter/material.dart';
import '../../../../core/constants/languages.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../../core/widgets/lingo_desk_checkbox.dart';
import '../../../../core/widgets/lingo_desk_dialog.dart';
import '../../../../core/widgets/lingo_desk_field.dart';
import '../../../../core/widgets/lingo_desk_text_field.dart';
import '../../domain/entities/translation_entry.dart';
import '../../domain/translation_replacer.dart';

/// What the user asked to replace.
class FindReplaceRequest {
  const FindReplaceRequest({
    required this.find,
    required this.replaceWith,
    required this.languages,
    required this.matchCase,
  });

  final String find;
  final String replaceWith;
  final List<String> languages;
  final bool matchCase;
}

/// Find and replace across many locales at once.
///
/// Shows a live count of how many values would change before anything is
/// written. That count is not decoration: replacing across every language
/// is one click with a very wide blast radius, and seeing "412 values will
/// change" when you expected 3 is the difference between catching a typo in
/// the search box and rewriting the whole file.
class FindReplaceDialog extends StatefulWidget {
  const FindReplaceDialog({
    super.key,
    required this.entries,
    required this.languages,
  });

  /// The rows currently loaded, used to compute the preview locally — the
  /// editor already holds them, so no round trip is needed to count.
  final List<TranslationEntry> entries;

  /// Every language the app tracks, source included: a rename can just as
  /// easily belong in the source column.
  final List<String> languages;

  static Future<FindReplaceRequest?> show(
    BuildContext context, {
    required List<TranslationEntry> entries,
    required List<String> languages,
  }) {
    return showDialog<FindReplaceRequest>(
      context: context,
      builder: (_) => FindReplaceDialog(entries: entries, languages: languages),
    );
  }

  @override
  State<FindReplaceDialog> createState() => _FindReplaceDialogState();
}

class _FindReplaceDialogState extends State<FindReplaceDialog> {
  final _find = TextEditingController();
  final _replace = TextEditingController();
  late final Set<String> _selected = widget.languages.toSet();
  bool _matchCase = true;

  @override
  void dispose() {
    _find.dispose();
    _replace.dispose();
    super.dispose();
  }

  /// How many cells the current settings would rewrite.
  int get _matchCount => TranslationReplacer.countMatches(
    values: [
      for (final entry in widget.entries)
        for (final language in _selected) entry.valueFor(language),
    ],
    find: _find.text,
    replaceWith: _replace.text,
    matchCase: _matchCase,
  );

  bool get _canApply => _find.text.isNotEmpty && _selected.isNotEmpty;

  void _submit() {
    if (!_canApply) {
      return;
    }
    Navigator.of(context).pop(
      FindReplaceRequest(
        find: _find.text,
        replaceWith: _replace.text,
        languages: _selected.toList(),
        matchCase: _matchCase,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);
    final count = _matchCount;

    return LingoDeskDialog(
      title: Text(LocaleKeys.editorFindReplace.tr()),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LingoDeskTextField(
            controller: _find,
            label: LocaleKeys.editorFindLabel.tr(),
            size: LingoDeskFieldSize.large,
            autofocus: true,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          LingoDeskTextField(
            controller: _replace,
            label: LocaleKeys.editorReplaceLabel.tr(),
            size: LingoDeskFieldSize.large,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: () => setState(() => _matchCase = !_matchCase),
            borderRadius: BorderRadius.circular(8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LingoDeskCheckbox(
                  value: _matchCase,
                  onChanged: (value) => setState(() => _matchCase = value),
                ),
                Text(
                  LocaleKeys.editorMatchCase.tr(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: tokens.foreground,
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            LocaleKeys.editorReplaceScope.tr(),
            style: theme.textTheme.bodySmall?.copyWith(
              color: tokens.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final language in widget.languages)
                _LanguageChip(
                  language: language,
                  selected: _selected.contains(language),
                  onToggle: () => setState(() {
                    if (!_selected.remove(language)) {
                      _selected.add(language);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            _find.text.isEmpty || count == 0
                ? LocaleKeys.editorReplacePreviewNone.tr()
                : LocaleKeys.editorReplacePreview.tr(
                    namedArgs: {'count': '$count'},
                  ),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: count > 0 ? tokens.accent : tokens.muted,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            LocaleKeys.editorReplaceValuesOnly.tr(),
            style: theme.textTheme.bodySmall?.copyWith(color: tokens.muted),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(LocaleKeys.commonCancel.tr()),
        ),
        FilledButton(
          onPressed: _canApply && count > 0 ? _submit : null,
          child: Text(LocaleKeys.editorReplaceAction.tr()),
        ),
      ],
    );
  }
}

class _LanguageChip extends StatelessWidget {
  const _LanguageChip({
    required this.language,
    required this.selected,
    required this.onToggle,
  });

  final String language;
  final bool selected;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);

    return InkWell(
      onTap: onToggle,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? tokens.brandFill : tokens.background,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? tokens.brandFillBorder : tokens.border,
          ),
        ),
        child: Text(
          '${SupportedLanguages.flagOf(language)}  '
          '${language.toUpperCase()}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: selected ? tokens.onBrandFill : tokens.muted,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
