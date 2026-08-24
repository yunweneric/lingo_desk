/// Plain-text find and replace over a single translation value.
///
/// Deliberately *not* a regular expression. A find-and-replace across every
/// locale at once is already a wide blast radius, and a stray `.` or `(`
/// silently matching more than the user meant is exactly the kind of
/// mistake that is invisible until it ships. Literal matching keeps the
/// preview count honest.
class TranslationReplacer {
  const TranslationReplacer._();

  /// [text] with every occurrence of [find] replaced.
  ///
  /// Returns [text] unchanged when [find] is empty, so an empty box in the
  /// dialog cannot rewrite every value into nothing.
  static String apply({
    required String text,
    required String find,
    required String replaceWith,
    bool matchCase = true,
  }) {
    if (find.isEmpty) {
      return text;
    }
    if (matchCase) {
      return text.replaceAll(find, replaceWith);
    }
    return text.replaceAll(
      RegExp(RegExp.escape(find), caseSensitive: false),
      replaceWith,
    );
  }

  /// How many of [values] would change, without changing any of them.
  ///
  /// Drives the count the dialog shows before the user commits, and is the
  /// same comparison the write path makes, so the preview cannot disagree
  /// with the result.
  static int countMatches({
    required Iterable<String> values,
    required String find,
    required String replaceWith,
    bool matchCase = true,
  }) {
    if (find.isEmpty) {
      return 0;
    }
    var count = 0;
    for (final value in values) {
      final after = apply(
        text: value,
        find: find,
        replaceWith: replaceWith,
        matchCase: matchCase,
      );
      if (after != value) {
        count++;
      }
    }
    return count;
  }
}
