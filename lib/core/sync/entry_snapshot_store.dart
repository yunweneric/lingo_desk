import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../constants/storage_keys.dart';
import '../errors/exceptions.dart';
import '../localization/export.dart';
import 'entry_differ.dart';

/// Which external source a snapshot describes.
///
/// One app can be linked to a project folder and pushed to the cloud at
/// the same time, and the two move independently, so each gets its own
/// baseline.
enum SnapshotSource {
  /// The imported project folder on disk.
  disk,

  /// The signed-in user's Firestore workspace.
  cloud,
}

/// A record of what an external source held the last time it was read.
class EntrySnapshot {
  const EntrySnapshot({
    required this.entries,
    required this.syncedAt,
    this.origin,
  });

  /// `key -> {language: value}` exactly as the source had it.
  final EntryMap entries;

  final DateTime syncedAt;

  /// Where the snapshot was taken from — the project root for [
  /// SnapshotSource.disk], the workspace id for the cloud. Purely
  /// informational, but it catches an app whose folder moved.
  final String? origin;

  bool get isEmpty => entries.isEmpty;
}

/// Reads and writes the per-app, per-source baselines the three-way merge
/// is built on.
///
/// The stored blob mirrors the translation store's shape so both are
/// readable with the same eyes:
///
/// ```json
/// {
///   "syncedAt": "2026-08-23T10:00:00.000",
///   "origin": "/Users/me/my_project",
///   "entries": {"nav.home": {"en": "Home"}}
/// }
/// ```
abstract class EntrySnapshotStore {
  /// Returns the stored baseline, or null when the app has never been
  /// synced against [source].
  Future<EntrySnapshot?> read(String appId, SnapshotSource source);

  /// Whether a baseline for [source] exists, without decoding it.
  ///
  /// The dashboard asks this once per app on every load purely to mark
  /// which apps the workspace holds a copy of, and parsing every entry
  /// map to answer "is there one" would make that load scale with the
  /// size of the translations rather than with the number of apps.
  Future<bool> has(String appId, SnapshotSource source);

  Future<void> write(
    String appId,
    SnapshotSource source,
    EntrySnapshot snapshot,
  );

  Future<void> clear(String appId, SnapshotSource source);
}

class EntrySnapshotStoreImpl implements EntrySnapshotStore {
  const EntrySnapshotStoreImpl({required this.preferences});

  final SharedPreferences preferences;

  @override
  Future<EntrySnapshot?> read(String appId, SnapshotSource source) async {
    final raw = preferences.getString(_keyFor(appId, source));
    if (raw == null || raw.isEmpty) {
      return null;
    }

    try {
      final blob = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final entriesJson = Map<String, dynamic>.from(
        blob['entries'] as Map? ?? {},
      );
      return EntrySnapshot(
        entries: entriesJson.map((key, value) {
          final values = Map<String, dynamic>.from(value as Map);
          return MapEntry(
            key,
            values.map(
              (language, cell) => MapEntry(language, cell?.toString() ?? ''),
            ),
          );
        }),
        syncedAt:
            DateTime.tryParse(blob['syncedAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        origin: blob['origin'] as String?,
      );
    } on FormatException catch (e) {
      // A corrupt baseline must not wedge the feature: dropping it costs
      // one noisy review, while throwing would block syncing entirely.
      await clear(appId, source);
      throw CacheException(
        LocaleKeys.errorsSnapshotCorrupt.tr(namedArgs: {'error': e.message}),
      );
    }
  }

  @override
  Future<bool> has(String appId, SnapshotSource source) async {
    final raw = preferences.getString(_keyFor(appId, source));
    return raw != null && raw.isNotEmpty;
  }

  @override
  Future<void> write(
    String appId,
    SnapshotSource source,
    EntrySnapshot snapshot,
  ) async {
    final blob = {
      'syncedAt': snapshot.syncedAt.toIso8601String(),
      if (snapshot.origin != null) 'origin': snapshot.origin,
      'entries': snapshot.entries,
    };
    final saved = await preferences.setString(
      _keyFor(appId, source),
      jsonEncode(blob),
    );
    if (!saved) {
      throw CacheException(LocaleKeys.errorsWriteSnapshot.tr());
    }
  }

  @override
  Future<void> clear(String appId, SnapshotSource source) async {
    await preferences.remove(_keyFor(appId, source));
  }

  static String _keyFor(String appId, SnapshotSource source) {
    return switch (source) {
      SnapshotSource.disk => StorageKeys.diskSnapshot(appId),
      SnapshotSource.cloud => StorageKeys.cloudSnapshot(appId),
    };
  }
}
