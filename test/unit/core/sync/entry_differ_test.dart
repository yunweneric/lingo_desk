import 'package:flutter_test/flutter_test.dart';
import 'package:lingo_desk/core/sync/entry_change.dart';
import 'package:lingo_desk/core/sync/entry_differ.dart';

/// The merge rules behind both project sync and cloud pull.
///
/// Worth testing properly because everything above this is a thin shell:
/// if the classification is wrong, the review sheet shows the wrong thing
/// and applying it writes the wrong thing, in two separate features.
void main() {
  const langs = {'en', 'fr'};

  EntryMap m(Map<String, Map<String, String>> value) => value;

  EntryDiff diff({
    EntryMap base = const {},
    EntryMap incoming = const {},
    EntryMap local = const {},
    Set<String> languages = langs,
  }) => EntryDiffer.diff(
    base: base,
    incoming: incoming,
    local: local,
    languages: languages,
  );

  group('EntryDiffer.diff classification', () {
    test('identical sides produce nothing at all', () {
      final result = diff(
        base: m({
          'a': {'en': 'A'},
        }),
        incoming: m({
          'a': {'en': 'A'},
        }),
        local: m({
          'a': {'en': 'A'},
        }),
      );

      expect(result.changes, isEmpty);
      expect(result.localOnlyCount, 0);
      expect(result.hasChanges, isFalse);
    });

    test('a value moved only on the other side is a remote change', () {
      final result = diff(
        base: m({
          'a': {'en': 'A'},
        }),
        incoming: m({
          'a': {'en': 'A2'},
        }),
        local: m({
          'a': {'en': 'A'},
        }),
      );

      expect(result.changes, hasLength(1));
      expect(result.changes.single.kind, EntryChangeKind.changedRemotely);
      expect(result.changes.single.incomingValue, 'A2');
      expect(result.changes.single.localValue, 'A');
    });

    test('a value moved only locally needs no decision', () {
      final result = diff(
        base: m({
          'a': {'en': 'A'},
        }),
        incoming: m({
          'a': {'en': 'A'},
        }),
        local: m({
          'a': {'en': 'MINE'},
        }),
      );

      // Counted so the UI can mention it, but not something to rule on:
      // the local value already wins.
      expect(result.changes, isEmpty);
      expect(result.localOnlyCount, 1);
    });

    test('both sides moved to different values is a conflict', () {
      final result = diff(
        base: m({
          'a': {'en': 'A'},
        }),
        incoming: m({
          'a': {'en': 'DISK'},
        }),
        local: m({
          'a': {'en': 'MINE'},
        }),
      );

      expect(result.changes.single.kind, EntryChangeKind.conflict);
      expect(result.hasConflicts, isTrue);
    });

    test('both sides moved to the SAME value is not a conflict', () {
      final result = diff(
        base: m({
          'a': {'en': 'A'},
        }),
        incoming: m({
          'a': {'en': 'SAME'},
        }),
        local: m({
          'a': {'en': 'SAME'},
        }),
      );

      expect(result.changes, isEmpty);
      expect(result.localOnlyCount, 0);
    });

    test('a key only the other side has is an addition', () {
      final result = diff(
        incoming: m({
          'n': {'en': 'New'},
        }),
      );

      expect(result.changes.single.kind, EntryChangeKind.addedRemotely);
      expect(result.changes.single.baseValue, isNull);
    });

    test('a key gone from the other side is a deletion', () {
      final result = diff(
        base: m({
          'a': {'en': 'A'},
        }),
        local: m({
          'a': {'en': 'A'},
        }),
      );

      expect(result.changes.single.kind, EntryChangeKind.deletedRemotely);
      expect(result.changes.single.incomingValue, isNull);
    });

    test('a deletion the user also edited locally is a conflict', () {
      final result = diff(
        base: m({
          'a': {'en': 'A'},
        }),
        local: m({
          'a': {'en': 'EDITED'},
        }),
      );

      expect(result.changes.single.kind, EntryChangeKind.conflict);
    });
  });

  group('EntryDiffer.diff blank handling', () {
    test('absent and empty mean the same thing', () {
      // The exporter writes "" for every key a locale has no value for, so
      // treating those as different would report a change per untranslated
      // cell on the very next scan.
      final result = diff(
        incoming: m({
          'a': {'en': ''},
        }),
      );

      expect(result.changes, isEmpty);
      expect(result.localOnlyCount, 0);
    });

    test('a save-to-project round trip is completely silent', () {
      final exported = m({
        'a': {'en': 'A', 'fr': ''},
        'b': {'en': 'B', 'fr': ''},
      });
      final result = diff(
        base: exported,
        incoming: exported,
        local: m({
          'a': {'en': 'A'},
          'b': {'en': 'B'},
        }),
      );

      expect(result.changes, isEmpty);
      expect(result.localOnlyCount, 0);
    });

    test('a key really removed still reads as a deletion, not a blanking', () {
      final result = diff(
        base: m({
          'a': {'en': 'A'},
        }),
        incoming: m({
          'a': {'fr': 'unrelated'},
        }),
        local: m({
          'a': {'en': 'A'},
        }),
      );

      final change = result.changes.singleWhere((c) => c.language == 'en');
      expect(change.kind, EntryChangeKind.deletedRemotely);
    });
  });

  group('EntryDiffer.diff scope', () {
    test('a language the source never carried is left alone', () {
      // Diffing one would read every cell as deleted there and offer to
      // wipe a locale the source simply does not know about.
      final result = diff(
        base: m({
          'a': {'en': 'A', 'de': 'D'},
        }),
        incoming: m({
          'a': {'en': 'A'},
        }),
        local: m({
          'a': {'en': 'A', 'de': 'D'},
        }),
        languages: {'en'},
      );

      expect(result.changes, isEmpty);
    });

    test('no languages means nothing to compare', () {
      final result = diff(
        incoming: m({
          'a': {'en': 'A'},
        }),
        languages: const {},
      );

      expect(result.changes, isEmpty);
    });

    test('changes come back sorted by key then language', () {
      final result = diff(
        incoming: m({
          'b': {'en': '1', 'fr': '2'},
          'a': {'fr': '3'},
        }),
      );

      expect(result.changes.map((c) => '${c.key}/${c.language}'), [
        'a/fr',
        'b/en',
        'b/fr',
      ]);
    });
  });

  group('EntryDiffer.defaultDirections', () {
    test('unambiguous changes are taken, conflicts are held back', () {
      final result = diff(
        base: m({
          'a': {'en': 'A'},
          'b': {'en': 'B'},
        }),
        incoming: m({
          'a': {'en': 'DISK'},
          'b': {'en': 'B2'},
        }),
        local: m({
          'a': {'en': 'MINE'},
          'b': {'en': 'B'},
        }),
      );

      final directions = result.defaultDirections;
      final conflict = result.changes.singleWhere(
        (c) => c.kind == EntryChangeKind.conflict,
      );
      final plain = result.changes.singleWhere(
        (c) => c.kind != EntryChangeKind.conflict,
      );

      expect(directions[conflict.id], ChangeDirection.keepLocal);
      expect(directions[plain.id], ChangeDirection.takeIncoming);
    });
  });

  group('EntryDiffer.apply', () {
    test('taking the incoming value writes it', () {
      final local = m({
        'a': {'en': 'A'},
      });
      final result = diff(
        base: local,
        incoming: m({
          'a': {'en': 'B'},
        }),
        local: local,
      );

      final merged = EntryDiffer.apply(
        local: local,
        changes: result.changes,
        directions: result.defaultDirections,
      );

      expect(merged['a']!['en'], 'B');
    });

    test('keeping the local value leaves it alone', () {
      final local = m({
        'a': {'en': 'MINE'},
      });
      final result = diff(
        base: m({
          'a': {'en': 'A'},
        }),
        incoming: m({
          'a': {'en': 'DISK'},
        }),
        local: local,
      );

      final merged = EntryDiffer.apply(
        local: local,
        changes: result.changes,
        directions: {result.changes.single.id: ChangeDirection.keepLocal},
      );

      expect(merged['a']!['en'], 'MINE');
    });

    test('accepting a deletion drops the key once it is empty', () {
      final local = m({
        'a': {'en': 'A'},
      });
      final result = diff(base: local, local: local);

      final merged = EntryDiffer.apply(
        local: local,
        changes: result.changes,
        directions: result.defaultDirections,
      );

      expect(merged.containsKey('a'), isFalse);
    });

    test('a deletion in one locale keeps the key for the others', () {
      final local = m({
        'a': {'en': 'A', 'fr': 'B'},
      });
      final result = diff(
        base: local,
        incoming: m({
          'a': {'fr': 'B'},
        }),
        local: local,
      );

      final merged = EntryDiffer.apply(
        local: local,
        changes: result.changes,
        directions: result.defaultDirections,
      );

      expect(merged['a'], {'fr': 'B'});
    });

    test('the input map is never mutated', () {
      final local = m({
        'a': {'en': 'A'},
      });
      final result = diff(
        base: local,
        incoming: m({
          'a': {'en': 'B'},
        }),
        local: local,
      );

      EntryDiffer.apply(
        local: local,
        changes: result.changes,
        directions: result.defaultDirections,
      );

      expect(local['a']!['en'], 'A');
    });

    test('an unlisted direction falls back to the default', () {
      final local = m({
        'a': {'en': 'A'},
      });
      final result = diff(
        base: local,
        incoming: m({
          'a': {'en': 'B'},
        }),
        local: local,
      );

      final merged = EntryDiffer.apply(
        local: local,
        changes: result.changes,
        directions: const {},
      );

      expect(merged['a']!['en'], 'B');
    });
  });

  group('EntryDiffer.nextBaseline', () {
    test('records what the source held, not the merged result', () {
      final next = EntryDiffer.nextBaseline(
        previous: m({
          'a': {'en': 'old'},
        }),
        incoming: m({
          'a': {'en': 'new'},
        }),
        languages: langs,
      );

      expect(next['a']!['en'], 'new');
    });

    test('languages the source never carried survive untouched', () {
      final next = EntryDiffer.nextBaseline(
        previous: m({
          'a': {'en': 'old', 'de': 'KEEP'},
        }),
        incoming: m({
          'a': {'en': 'new'},
        }),
        languages: {'en'},
      );

      expect(next['a']!['de'], 'KEEP');
      expect(next['a']!['en'], 'new');
    });
  });

  group('round trips', () {
    // The property that makes the feature usable rather than merely
    // correct: a decision the user made must stay made.
    test('keeping the local value does not ask again next run', () {
      final base = m({
        'a': {'en': 'A'},
      });
      final onDisk = m({
        'a': {'en': 'DISK'},
      });
      final local = m({
        'a': {'en': 'MINE'},
      });

      final first = diff(base: base, incoming: onDisk, local: local);
      final merged = EntryDiffer.apply(
        local: local,
        changes: first.changes,
        directions: {first.changes.single.id: ChangeDirection.keepLocal},
      );
      final nextBase = EntryDiffer.nextBaseline(
        previous: base,
        incoming: onDisk,
        languages: langs,
      );

      final second = diff(base: nextBase, incoming: onDisk, local: merged);

      expect(second.changes, isEmpty, reason: 'must not re-prompt');
      expect(second.localOnlyCount, 1, reason: 'still a local-only edit');
    });

    test('taking the incoming value leaves both sides in step', () {
      final base = m({
        'a': {'en': 'A'},
      });
      final onDisk = m({
        'a': {'en': 'DISK'},
      });
      final local = m({
        'a': {'en': 'MINE'},
      });

      final first = diff(base: base, incoming: onDisk, local: local);
      final merged = EntryDiffer.apply(
        local: local,
        changes: first.changes,
        directions: {first.changes.single.id: ChangeDirection.takeIncoming},
      );
      final nextBase = EntryDiffer.nextBaseline(
        previous: base,
        incoming: onDisk,
        languages: langs,
      );

      final second = diff(base: nextBase, incoming: onDisk, local: merged);

      expect(second.changes, isEmpty);
      expect(second.localOnlyCount, 0);
    });
  });
}
