/// Conversion between plain Dart values and Firestore's REST wire format.
///
/// The REST API tags every value with its type — `{"stringValue": "x"}`
/// rather than `"x"` — so a document is a map of tagged values and reading
/// one back means untagging it. Only the types LingoDesk actually stores are
/// handled; anything unknown decodes to null rather than throwing, so a
/// document written by a newer build cannot break an older one.
class FirestoreValue {
  const FirestoreValue._();

  /// Tags a Dart value for the wire.
  static Map<String, Object?> encode(Object? value) {
    if (value == null) {
      return const {'nullValue': null};
    }
    if (value is String) {
      return {'stringValue': value};
    }
    if (value is bool) {
      return {'booleanValue': value};
    }
    if (value is int) {
      // Firestore carries 64-bit integers as strings, because JSON numbers
      // cannot represent them all exactly.
      return {'integerValue': '$value'};
    }
    if (value is double) {
      return {'doubleValue': value};
    }
    if (value is DateTime) {
      return {'timestampValue': value.toUtc().toIso8601String()};
    }
    if (value is Map) {
      return {
        'mapValue': {
          'fields': {
            for (final entry in value.entries)
              '${entry.key}': encode(entry.value),
          },
        },
      };
    }
    if (value is Iterable) {
      return {
        'arrayValue': {
          'values': [for (final item in value) encode(item)],
        },
      };
    }
    throw ArgumentError('Unsupported Firestore value: ${value.runtimeType}');
  }

  /// Untags a wire value.
  static Object? decode(Object? wire) {
    if (wire is! Map) {
      return null;
    }
    if (wire.containsKey('nullValue')) {
      return null;
    }
    if (wire['stringValue'] case final String value) {
      return value;
    }
    if (wire['booleanValue'] case final bool value) {
      return value;
    }
    if (wire['integerValue'] case final Object value) {
      return int.tryParse('$value');
    }
    if (wire['doubleValue'] case final num value) {
      return value.toDouble();
    }
    if (wire['timestampValue'] case final String value) {
      return DateTime.tryParse(value);
    }
    if (wire['mapValue'] case final Map map) {
      final fields = map['fields'];
      if (fields is! Map) {
        return <String, Object?>{};
      }
      return {
        for (final entry in fields.entries) '${entry.key}': decode(entry.value),
      };
    }
    if (wire['arrayValue'] case final Map array) {
      final values = array['values'];
      if (values is! List) {
        return const <Object?>[];
      }
      return [for (final item in values) decode(item)];
    }
    return null;
  }

  /// Wraps [data] as a document body: `{"fields": {...}}`.
  static Map<String, Object?> document(Map<String, Object?> data) => {
    'fields': {
      for (final entry in data.entries) entry.key: encode(entry.value),
    },
  };

  /// Untags a document's `fields` into a plain map.
  static Map<String, Object?> fieldsOf(Map<String, Object?> document) {
    final fields = document['fields'];
    if (fields is! Map) {
      return {};
    }
    return {
      for (final entry in fields.entries) '${entry.key}': decode(entry.value),
    };
  }

  /// Last segment of a document's `name`, i.e. its id.
  static String idOf(Map<String, Object?> document) {
    final name = document['name'];
    if (name is! String || name.isEmpty) {
      return '';
    }
    return name.split('/').last;
  }
}
