import 'entry_change.dart';

/// Nested `key -> {language: value}` map, the shape every translation store
/// in the app already uses.
typedef EntryMap = Map<String, Map<String, String>>;

/// The outcome of reconciling the local store against an external source.
class EntryDiff {
  const EntryDiff({required this.changes, required this.localOnlyCount});

  const EntryDiff.empty() : changes = const [], localOnlyCount = 0;

  /// Differences that need applying or deciding on, sorted by key then
  /// language so the review sheet is stable between runs.
  final List<EntryChange> changes;

  /// Cells edited locally since the last sync that the other side has not
  /// touched. Nothing to reconcile — the local value already wins — but
  /// worth telling the user about, because it is exactly what a write-back
  /// would push out.
  final int localOnlyCount;

  bool get hasChanges => changes.isNotEmpty;

  List<EntryChange> get conflicts =>
      changes.where((change) => change.needsDecision).toList();

  bool get hasConflicts => changes.any((change) => change.needsDecision);

  int countOf(EntryChangeKind kind) =>
      changes.where((change) => change.kind == kind).length;

  /// Changes grouped by translation key, preserving the sorted order, so
  /// the UI can show one row per key with its differing languages beneath.
  Map<String, List<EntryChange>> get byKey {
    final grouped = <String, List<EntryChange>>{};
    for (final change in changes) {
      grouped.putIfAbsent(change.key, () => []).add(change);
    }
    return grouped;
  }

  /// Every change's default direction, the starting point for a review the
  /// user has not touched yet.
  Map<String, ChangeDirection> get defaultDirections => {
    for (final change in changes) change.id: change.defaultDirection,
  };
}

/// Three-way reconciliation between a baseline, an external source and the
/// local store.
///
/// The baseline is *what the external source last held*, not the merged
/// result of the last sync. That distinction is what makes the outcome
/// stable: a cell the user chose to keep stays "changed locally" on the
/// next run instead of being re-reported as an incoming change forever.
class EntryDiffer {
  const EntryDiffer._();

  /// Classifies every cell of [languages] across the union of keys in
  /// [base], [incoming] and [local].
  ///
  /// [languages] bounds the comparison, and passing it is not optional
  /// bookkeeping: an external source only carries the languages it knows
  /// about. Diffing a language the source never had would read every one
  /// of its cells as deleted there and offer to wipe them. Callers pass
  /// the languages the source actually returned.
  static EntryDiff diff({
    required EntryMap base,
    required EntryMap incoming,
    required EntryMap local,
    required Set<String> languages,
  }) {
    if (languages.isEmpty) {
      return const EntryDiff.empty();
    }

    final keys = <String>{
      ...base.keys,
      ...incoming.keys,
      ...local.keys,
    }.toList()..sort();
    final sortedLanguages = languages.toList()..sort();

    final changes = <EntryChange>[];
    var localOnly = 0;

    for (final key in keys) {
      for (final language in sortedLanguages) {
        final baseValue = base[key]?[language];
        final incomingValue = incoming[key]?[language];
        final localValue = local[key]?[language];

        // Already agree: nothing to say about this cell.
        if (_same(incomingValue, localValue)) {
          continue;
        }

        // The other side never moved, so the local edit stands on its own
        // and needs no decision.
        if (_same(incomingValue, baseValue)) {
          localOnly++;
          continue;
        }

        final kind = _same(localValue, baseValue)
            ? _remoteKindFor(baseValue, incomingValue)
            // Both sides moved, to different values.
            : EntryChangeKind.conflict;

        changes.add(
          EntryChange(
            key: key,
            language: language,
            kind: kind,
            baseValue: baseValue,
            incomingValue: incomingValue,
            localValue: localValue,
          ),
        );
      }
    }

    return EntryDiff(changes: changes, localOnlyCount: localOnly);
  }

  /// Whether two cells mean the same thing.
  ///
  /// An absent cell and a blank one are the same state — untranslated —
  /// and the app already treats them alike everywhere else. They have to
  /// compare equal here too: the exporter writes `""` for every key a
  /// locale has no value for, so without this a save-to-project would make
  /// the next sync report every untranslated cell as a new arrival.
  static bool _same(String? a, String? b) => (a ?? '') == (b ?? '');

  /// Which flavour of one-sided change happened, once it is known that only
  /// the external source moved.
  ///
  /// Presence is judged on the raw values, not the normalised ones, so a
  /// key genuinely removed from a file still reads as a deletion rather
  /// than as an edit to blank.
  static EntryChangeKind _remoteKindFor(String? baseValue, String? incoming) {
    if (baseValue == null) {
      return EntryChangeKind.addedRemotely;
    }
    if (incoming == null) {
      return EntryChangeKind.deletedRemotely;
    }
    return EntryChangeKind.changedRemotely;
  }

  /// Produces the new local entries from [local] plus the resolved
  /// [changes].
  ///
  /// [directions] is keyed by [EntryChange.id]; a change missing from it
  /// falls back to its [EntryChange.defaultDirection]. [local] is not
  /// mutated.
  static EntryMap apply({
    required EntryMap local,
    required List<EntryChange> changes,
    required Map<String, ChangeDirection> directions,
  }) {
    final result = <String, Map<String, String>>{
      for (final entry in local.entries) entry.key: {...entry.value},
    };

    for (final change in changes) {
      final direction = directions[change.id] ?? change.defaultDirection;
      if (direction == ChangeDirection.keepLocal) {
        continue;
      }

      final incoming = change.incomingValue;
      if (incoming == null) {
        // Deleted on the other side and the user accepted it.
        final values = result[change.key];
        if (values == null) {
          continue;
        }
        values.remove(change.language);
        if (values.isEmpty) {
          result.remove(change.key);
        }
        continue;
      }

      result.putIfAbsent(change.key, () => {})[change.language] = incoming;
    }

    return result;
  }

  /// The baseline to store after a sync: what the external source held at
  /// the moment it was read, restricted to [languages].
  ///
  /// Cells of other languages are carried over from [previous] untouched,
  /// so syncing a source that only knows some of an app's languages does
  /// not erase what is known about the rest.
  static EntryMap nextBaseline({
    required EntryMap previous,
    required EntryMap incoming,
    required Set<String> languages,
  }) {
    final result = <String, Map<String, String>>{};

    for (final entry in previous.entries) {
      final kept = {
        for (final value in entry.value.entries)
          if (!languages.contains(value.key)) value.key: value.value,
      };
      if (kept.isNotEmpty) {
        result[entry.key] = kept;
      }
    }

    for (final entry in incoming.entries) {
      final incomingForLanguages = {
        for (final value in entry.value.entries)
          if (languages.contains(value.key)) value.key: value.value,
      };
      if (incomingForLanguages.isEmpty) {
        continue;
      }
      result.putIfAbsent(entry.key, () => {}).addAll(incomingForLanguages);
    }

    return result;
  }
}
