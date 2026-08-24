import '../../../core/constants/languages.dart';

/// Resolves a translation file to a supported language code.
///
/// Tries the file name first (`fr.json` -> `fr`, `en.intl.json` -> `en`,
/// `pt-BR.json` -> `pt`), then falls back to the folder the file sits in
/// so locale directories work too (`translations/en/common.json` -> `en`).
///
/// Returns `null` when neither resolves to a locale the app supports.
String? resolveLanguage({
  required String fileName,
  required String parentDirName,
}) {
  return _codeFrom(languageStemOf(fileName)) ?? _codeFrom(parentDirName);
}

/// The part of [fileName] before its first dot, lowercased.
///
/// Any leading directories are stripped first, so both `/` and `\` paths
/// are accepted.
String languageStemOf(String fileName) {
  final base = fileName.split('/').last.split(r'\').last;
  final dotIndex = base.indexOf('.');
  final stem = dotIndex == -1 ? base : base.substring(0, dotIndex);
  return stem.toLowerCase();
}

/// Matches [candidate] against the supported locales.
///
/// Three shapes, tried in order:
///
/// 1. the whole thing (`fr`)
/// 2. with a region or script suffix dropped (`pt_BR` -> `pt`,
///    `zh-hans` -> `zh`)
/// 3. a locale sitting at the *end* of a longer name
///    (`app_en` -> `en`, `messages_fr` -> `fr`, `app_en_US` -> `en`)
///
/// The third case is what most projects that prefix their files look like,
/// and without it every one of them resolved to nothing. Scanning from the
/// end matters: in `app_en` the locale is last, and taking the first
/// segment would test `app`.
String? _codeFrom(String candidate) {
  final normalized = candidate.trim().toLowerCase();
  if (normalized.isEmpty) {
    return null;
  }
  if (SupportedLanguages.supports(normalized)) {
    return normalized;
  }

  final segments = normalized
      .split(RegExp('[-_]'))
      .where((segment) => segment.isNotEmpty)
      .toList();
  if (segments.isEmpty) {
    return null;
  }

  // `pt_BR` and friends: the locale leads and the region follows.
  if (SupportedLanguages.supports(segments.first)) {
    return segments.first;
  }

  // `app_en`, `app_en_US`: the locale trails a prefix. Walking backwards
  // finds `en` in both without mistaking `us` for a language.
  for (final segment in segments.reversed) {
    if (SupportedLanguages.supports(segment)) {
      return segment;
    }
  }
  return null;
}
