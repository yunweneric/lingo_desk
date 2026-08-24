/// Utilities to convert between nested localization JSON and the
/// dot-notation format used by the translation editor.
///
/// ```json
/// {"nav": {"home": "Home"}}  <->  {"nav.home": "Home"}
/// ```
class JsonFlattener {
  const JsonFlattener._();

  /// Flattens a nested JSON map into dot-notation keys.
  ///
  /// Non-string leaf values are stringified. Lists are indexed
  /// (`items.0`, `items.1`, ...).
  static Map<String, String> flatten(
    Map<String, dynamic> json, {
    String prefix = '',
  }) {
    final result = <String, String>{};

    json.forEach((key, value) {
      final fullKey = prefix.isEmpty ? key : '$prefix.$key';

      if (value is Map<String, dynamic>) {
        result.addAll(flatten(value, prefix: fullKey));
      } else if (value is Map) {
        result.addAll(
          flatten(Map<String, dynamic>.from(value), prefix: fullKey),
        );
      } else if (value is List) {
        for (var index = 0; index < value.length; index++) {
          final item = value[index];
          if (item is Map) {
            result.addAll(
              flatten(
                Map<String, dynamic>.from(item),
                prefix: '$fullKey.$index',
              ),
            );
          } else {
            result['$fullKey.$index'] = item?.toString() ?? '';
          }
        }
      } else {
        result[fullKey] = value?.toString() ?? '';
      }
    });

    return result;
  }

  /// Reconstructs a nested JSON map from dot-notation keys.
  ///
  /// Keys are inserted in sorted order so exported files are stable, and
  /// index-shaped groups are turned back into lists — see [_restoreLists].
  static Map<String, dynamic> unflatten(Map<String, String> flat) {
    final result = <String, dynamic>{};
    final sortedKeys = flat.keys.toList()..sort();

    for (final flatKey in sortedKeys) {
      final segments = flatKey.split('.');
      var node = result;

      for (var index = 0; index < segments.length - 1; index++) {
        final segment = segments[index];
        final child = node[segment];
        if (child is Map<String, dynamic>) {
          node = child;
        } else {
          // Overwrites conflicting scalar values with a nested object.
          final created = <String, dynamic>{};
          node[segment] = created;
          node = created;
        }
      }

      final leaf = segments.last;
      if (node[leaf] is! Map) {
        node[leaf] = flat[flatKey];
      }
    }

    // The root of a locale file is an object, never an array, so only the
    // values below it are considered.
    return {
      for (final entry in result.entries) entry.key: _restoreLists(entry.value),
    };
  }

  /// Turns `{"0": a, "1": b}` back into `[a, b]`, depth first.
  ///
  /// [flatten] indexes a list as `days.0`, `days.1`, which reads back as a
  /// map of numeric keys. Leaving it that way rewrites `["Mon","Tue"]` as
  /// `{"0":"Mon","1":"Tue"}` on the next export — silently changing the
  /// shape of a file the app that consumes it is indexing into.
  ///
  /// The reverse is genuinely ambiguous: a map whose keys happen to be
  /// `"0"`, `"1"`, … is indistinguishable from a list once flattened, and
  /// nothing in storage records which it was. This errs towards a list,
  /// because lists of strings (weekdays, months, onboarding slides) are
  /// common in locale files and objects keyed by consecutive integers from
  /// zero are not. Recording the original shape at import would remove the
  /// guess, and is the proper fix if that assumption ever bites.
  static Object? _restoreLists(Object? node) {
    if (node is! Map<String, dynamic>) {
      return node;
    }

    final restored = <String, dynamic>{
      for (final entry in node.entries) entry.key: _restoreLists(entry.value),
    };

    if (!_isIndexShaped(restored)) {
      return restored;
    }
    return [
      for (var index = 0; index < restored.length; index++) restored['$index'],
    ];
  }

  /// Whether [node] is exactly `0 .. length - 1` and nothing else.
  ///
  /// Checking every index rather than just counting rejects a map that has
  /// numeric keys with a gap, or numeric keys mixed with named ones — both
  /// of which were objects to begin with.
  static bool _isIndexShaped(Map<String, dynamic> node) {
    if (node.isEmpty) {
      return false;
    }
    for (var index = 0; index < node.length; index++) {
      if (!node.containsKey('$index')) {
        return false;
      }
    }
    return true;
  }

  /// Whether [key] is a valid dot-notation translation key.
  ///
  /// Segments must be non-empty and contain letters, digits, `_` or `-`.
  static bool isValidKey(String key) {
    if (key.isEmpty) {
      return false;
    }
    final segmentPattern = RegExp(r'^[A-Za-z0-9_-]+$');
    return key.split('.').every(segmentPattern.hasMatch);
  }
}
