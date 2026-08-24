/// Compares the placeholders in a source string against a translation.
///
/// A translation that drops `{count}` or invents `{cout}` is not a
/// cosmetic problem: the framework interpolating it will either render the
/// literal braces or throw, and it ships looking fine because the cell is
/// full. The grid already holds both strings side by side, so it can see
/// this without anyone asking it to.
///
/// Deliberately syntax-agnostic within reason — the same check covers the
/// three shapes localization files actually use:
///
/// - `{name}` — ICU, Flutter ARB, i18next
/// - `{{name}}` — Handlebars-style i18next and Vue
/// - `%s`, `%1$s`, `%d` — printf, Android, gettext
class PlaceholderCheck {
  const PlaceholderCheck._();

  /// `{name}` and `{{name}}`. The inner group ignores the doubled braces so
  /// both spellings collapse to the same token, and ICU's `{count, plural,
  /// ...}` matches on its argument name alone, which is the part that has
  /// to survive translation.
  static final _braced = RegExp(r'\{\{?\s*([A-Za-z0-9_]+)\s*[,}]');

  /// `%s`, `%d`, `%1$s` and friends.
  static final _printf = RegExp(r'%(\d+\$)?[sdfx]');

  /// Every placeholder in [text], as a multiset — repeats are kept, because
  /// a translation using `{name}` once where the source uses it twice is
  /// still a difference worth seeing.
  static List<String> placeholdersIn(String text) {
    final found = <String>[
      for (final match in _braced.allMatches(text)) '{${match.group(1)}}',
      for (final match in _printf.allMatches(text)) match.group(0)!,
    ]..sort();
    return found;
  }

  /// Placeholders present in [source] but absent from [translation].
  ///
  /// This is the one that breaks at runtime, so it is reported separately
  /// from the merely suspicious case below.
  static List<String> missingFrom({
    required String source,
    required String translation,
  }) => _difference(placeholdersIn(source), placeholdersIn(translation));

  /// Placeholders in [translation] that the source never had — usually a
  /// typo in the placeholder name, which reads as a missing one *and* an
  /// extra one.
  static List<String> unexpectedIn({
    required String source,
    required String translation,
  }) => _difference(placeholdersIn(translation), placeholdersIn(source));

  /// Whether [translation] disagrees with [source] about placeholders.
  ///
  /// A blank translation is untranslated, not wrong: the grid already
  /// reports those as missing and flagging them twice would be noise.
  static bool disagrees({required String source, required String translation}) {
    if (translation.trim().isEmpty) {
      return false;
    }
    return missingFrom(source: source, translation: translation).isNotEmpty ||
        unexpectedIn(source: source, translation: translation).isNotEmpty;
  }

  /// Items of [a] left over after removing one occurrence per item of [b].
  static List<String> _difference(List<String> a, List<String> b) {
    final remaining = [...b];
    final result = <String>[];
    for (final item in a) {
      if (!remaining.remove(item)) {
        result.add(item);
      }
    }
    return result;
  }
}
