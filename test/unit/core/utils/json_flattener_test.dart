import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_desk/core/utils/json_flattener.dart';

/// Every import and every export passes through this pair, so anything it
/// loses is lost from the user's actual source files.
void main() {
  Map<String, String> flattenJson(String source) => JsonFlattener.flatten(
    Map<String, dynamic>.from(jsonDecode(source) as Map),
  );

  String roundTrip(String source) =>
      jsonEncode(JsonFlattener.unflatten(flattenJson(source)));

  group('flatten', () {
    test('nests with dots', () {
      expect(flattenJson('{"nav":{"home":"Home"}}'), {'nav.home': 'Home'});
    });

    test('indexes lists', () {
      expect(flattenJson('{"days":["Mon","Tue"]}'), {
        'days.0': 'Mon',
        'days.1': 'Tue',
      });
    });

    test('stringifies non-string leaves', () {
      expect(flattenJson('{"n":1,"b":true}'), {'n': '1', 'b': 'true'});
    });

    test('handles objects inside lists', () {
      expect(flattenJson('{"steps":[{"title":"One"}]}'), {
        'steps.0.title': 'One',
      });
    });
  });

  group('round trip', () {
    test('objects survive', () {
      expect(roundTrip('{"nav":{"home":"Home"}}'), '{"nav":{"home":"Home"}}');
    });

    test('a list of strings survives as a list', () {
      // Regression: this used to come back as {"0":"Mon","1":"Tue"}, which
      // breaks any consumer doing t('days')[0].
      expect(roundTrip('{"days":["Mon","Tue"]}'), '{"days":["Mon","Tue"]}');
    });

    test('a list of objects survives', () {
      expect(
        roundTrip('{"steps":[{"title":"One"},{"title":"Two"}]}'),
        '{"steps":[{"title":"One"},{"title":"Two"}]}',
      );
    });

    test('a list nested inside an object survives', () {
      expect(
        roundTrip('{"about":{"tags":["a","b","c"]}}'),
        '{"about":{"tags":["a","b","c"]}}',
      );
    });

    test('ten or more entries keep their order', () {
      // Sorting keys as strings gives 0, 1, 10, 11, 2 ... so rebuilding by
      // index rather than by iteration order is what keeps this right.
      final items = List.generate(12, (i) => 'item$i');
      expect(
        roundTrip(jsonEncode({'list': items})),
        jsonEncode({'list': items}),
      );
    });

    test('a list beside ordinary keys survives', () {
      expect(
        roundTrip('{"days":["Mon"],"nav":{"home":"Home"}}'),
        '{"days":["Mon"],"nav":{"home":"Home"}}',
      );
    });
  });

  group('what stays an object', () {
    test('numeric keys with a gap are not a list', () {
      expect(JsonFlattener.unflatten({'x.0': 'a', 'x.2': 'b'}), {
        'x': {'0': 'a', '2': 'b'},
      });
    });

    test('numeric keys not starting at zero are not a list', () {
      expect(JsonFlattener.unflatten({'x.1': 'a', 'x.2': 'b'}), {
        'x': {'1': 'a', '2': 'b'},
      });
    });

    test('numeric keys mixed with named ones are not a list', () {
      expect(JsonFlattener.unflatten({'x.0': 'a', 'x.other': 'b'}), {
        'x': {'0': 'a', 'other': 'b'},
      });
    });

    test('the root is never turned into a list', () {
      // A locale file is an object; emitting a bare JSON array would be
      // unreadable to every consumer.
      final result = JsonFlattener.unflatten({'0': 'a', '1': 'b'});
      expect(result, isA<Map<String, dynamic>>());
      expect(result, {'0': 'a', '1': 'b'});
    });
  });

  group('isValidKey', () {
    test('accepts dotted alphanumeric keys', () {
      expect(JsonFlattener.isValidKey('nav.home'), isTrue);
      expect(JsonFlattener.isValidKey('a_b-c.0'), isTrue);
    });

    test('rejects empty and malformed keys', () {
      expect(JsonFlattener.isValidKey(''), isFalse);
      expect(JsonFlattener.isValidKey('nav..home'), isFalse);
      expect(JsonFlattener.isValidKey('nav.'), isFalse);
      expect(JsonFlattener.isValidKey('nav home'), isFalse);
    });
  });
}
