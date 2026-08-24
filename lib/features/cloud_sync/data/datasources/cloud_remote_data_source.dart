import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../../core/errors/exceptions.dart';
import '../../../../core/firebase/cloud_availability.dart';
import '../../../../core/firebase/firebase_config.dart';
import '../../../../core/firebase/firestore_value.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/sync/export.dart';
import '../../domain/entities/cloud_app.dart';

/// Everything that talks to Firestore, over its REST API.
///
/// Layout, one subtree per user so a security rule is a single
/// `request.auth.uid == uid` comparison:
///
/// ```
/// users/{uid}/apps/{appId}             metadata
/// users/{uid}/apps/{appId}/chunks/{i}  { entries: {key: {lang: value}} }
/// ```
///
/// Rules apply exactly as they would through the SDK — REST goes through
/// the same enforcement — so the id token on every request is what
/// authorises it.
abstract class CloudRemoteDataSource {
  Future<List<CloudApp>> listApps(String idToken, String uid);

  Future<CloudApp?> getApp(String idToken, String uid, String appId);

  Future<EntryMap> getEntries(String idToken, String uid, String appId);

  Future<CloudApp> putApp(
    String idToken,
    String uid,
    CloudApp app,
    EntryMap entries,
  );

  Future<void> deleteApp(String idToken, String uid, String appId);
}

class CloudRemoteDataSourceImpl implements CloudRemoteDataSource {
  const CloudRemoteDataSourceImpl({required this.client});

  final http.Client client;

  /// Keys per chunk document.
  ///
  /// A Firestore document is capped at 1 MiB. At ~500 keys a chunk even
  /// long values stay far inside that, and a big app becomes a handful of
  /// documents rather than one that fails to write at all.
  static const int _chunkSize = 500;

  /// Largest icon worth pushing, in base64 characters.
  ///
  /// Icons ride inline on the app document, so an oversized one would take
  /// the whole write down with it. Past this it is dropped and the rest of
  /// the push proceeds.
  static const int _maxIconLength = 200 * 1024;

  @override
  Future<List<CloudApp>> listApps(String idToken, String uid) async {
    final documents = await _list(idToken, 'users/$uid/apps');
    final apps = [
      for (final doc in documents)
        if (_toApp(FirestoreValue.idOf(doc), FirestoreValue.fieldsOf(doc))
            case final app?)
          app,
    ];
    // Sorted here rather than with an `orderBy` query, which would need a
    // composite index for no gain on a list this small.
    apps.sort((a, b) => b.pushedAt.compareTo(a.pushedAt));
    return apps;
  }

  @override
  Future<CloudApp?> getApp(String idToken, String uid, String appId) async {
    final doc = await _get(idToken, 'users/$uid/apps/$appId');
    if (doc == null) {
      return null;
    }
    return _toApp(appId, FirestoreValue.fieldsOf(doc));
  }

  @override
  Future<EntryMap> getEntries(String idToken, String uid, String appId) async {
    final chunks = await _list(idToken, 'users/$uid/apps/$appId/chunks');
    final entries = <String, Map<String, String>>{};

    for (final chunk in chunks) {
      final raw = FirestoreValue.fieldsOf(chunk)['entries'];
      if (raw is! Map) {
        continue;
      }
      raw.forEach((key, value) {
        if (value is! Map) {
          return;
        }
        entries.putIfAbsent('$key', () => {}).addAll({
          for (final cell in value.entries)
            '${cell.key}': '${cell.value ?? ''}',
        });
      });
    }
    return entries;
  }

  @override
  Future<CloudApp> putApp(
    String idToken,
    String uid,
    CloudApp app,
    EntryMap entries,
  ) async {
    final icon = app.iconImage;
    final keys = entries.keys.toList()..sort();
    final chunkCount = keys.isEmpty ? 0 : (keys.length / _chunkSize).ceil();

    // Sorted so a re-push of unchanged content produces identical chunks
    // and a key never drifts between documents for no reason.
    await _patch(idToken, 'users/$uid/apps/${app.id}', {
      'name': app.name,
      'sourceLanguage': app.sourceLanguage,
      'targetLanguages': app.targetLanguages,
      'createdAt': app.createdAt,
      'updatedAt': app.updatedAt,
      'pushedAt': app.pushedAt,
      'keyCount': keys.length,
      'chunkCount': chunkCount,
      if (icon != null && icon.length <= _maxIconLength) 'iconImage': icon,
    });

    for (var index = 0; index < chunkCount; index++) {
      final slice = keys.skip(index * _chunkSize).take(_chunkSize);
      await _patch(idToken, 'users/$uid/apps/${app.id}/chunks/$index', {
        'entries': {for (final key in slice) key: entries[key]},
      });
    }

    // An app that shrank leaves chunks behind; without this they would be
    // read back on the next pull as keys that no longer exist.
    final existing = await _list(idToken, 'users/$uid/apps/${app.id}/chunks');
    for (final doc in existing) {
      final index = int.tryParse(FirestoreValue.idOf(doc));
      if (index == null || index >= chunkCount) {
        await _delete(
          idToken,
          'users/$uid/apps/${app.id}/chunks/${FirestoreValue.idOf(doc)}',
        );
      }
    }

    return app;
  }

  @override
  Future<void> deleteApp(String idToken, String uid, String appId) async {
    final chunks = await _list(idToken, 'users/$uid/apps/$appId/chunks');
    for (final doc in chunks) {
      await _delete(
        idToken,
        'users/$uid/apps/$appId/chunks/${FirestoreValue.idOf(doc)}',
      );
    }
    await _delete(idToken, 'users/$uid/apps/$appId');
  }

  // -------------------------------------------------------------------

  /// Reads one document, or null when it does not exist.
  Future<Map<String, Object?>?> _get(String idToken, String path) async {
    final response = await _send(
      idToken,
      () => client.get(
        FirebaseConfig.firestore(path),
        headers: _headers(idToken),
      ),
      allowNotFound: true,
    );
    return response;
  }

  /// Reads every document in a collection, following pagination.
  Future<List<Map<String, Object?>>> _list(String idToken, String path) async {
    final documents = <Map<String, Object?>>[];
    String? pageToken;

    do {
      // Copied out of the loop variable so the closure below captures a
      // value rather than something that moves under it.
      final cursor = pageToken;
      final body = await _send(
        idToken,
        () => client.get(
          FirebaseConfig.firestore(
            path,
            query: {'pageSize': '300', if (cursor != null) 'pageToken': cursor},
          ),
          headers: _headers(idToken),
        ),
        // A collection with nothing in it 404s on some paths and returns an
        // empty body on others; both mean "no documents".
        allowNotFound: true,
      );

      final page = body?['documents'];
      if (page is List) {
        for (final doc in page) {
          if (doc is Map) {
            documents.add(Map<String, Object?>.from(doc));
          }
        }
      }
      pageToken = body?['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty);

    return documents;
  }

  /// Writes a document, creating it if it does not exist.
  Future<void> _patch(
    String idToken,
    String path,
    Map<String, Object?> data,
  ) async {
    await _send(
      idToken,
      () => client.patch(
        FirebaseConfig.firestore(path),
        headers: _headers(idToken),
        body: jsonEncode(FirestoreValue.document(data)),
      ),
    );
  }

  Future<void> _delete(String idToken, String path) async {
    await _send(
      idToken,
      () => client.delete(
        FirebaseConfig.firestore(path),
        headers: _headers(idToken),
      ),
      allowNotFound: true,
    );
  }

  static Map<String, String> _headers(String idToken) => {
    'Authorization': 'Bearer $idToken',
    'Content-Type': 'application/json',
  };

  /// Runs a request and turns anything other than a 2xx into a
  /// [CloudException].
  Future<Map<String, Object?>?> _send(
    String idToken,
    Future<http.Response> Function() request, {
    bool allowNotFound = false,
  }) async {
    if (!CloudAvailability.isEnabled) {
      throw CloudException(LocaleKeys.errorsCloudUnavailable.tr());
    }

    final http.Response response;
    try {
      response = await request();
    } on Exception catch (e) {
      throw CloudException(
        LocaleKeys.errorsCloudRead.tr(namedArgs: {'error': '$e'}),
      );
    }

    if (response.statusCode == 404 && allowNotFound) {
      return null;
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CloudException(_messageFor(response));
    }

    if (response.body.isEmpty) {
      return null;
    }
    try {
      return Map<String, Object?>.from(jsonDecode(response.body) as Map);
    } on FormatException {
      return null;
    }
  }

  static String _messageFor(http.Response response) {
    String detail = '${response.statusCode}';
    try {
      final body = jsonDecode(response.body);
      if (body is Map && body['error'] is Map) {
        detail = '${(body['error'] as Map)['message'] ?? detail}';
      }
    } on FormatException {
      // Keep the status code.
    }

    // 401/403 from Firestore is almost always the rules rejecting the
    // request or an expired token, which reads very differently to the user
    // than a transport failure.
    final key = switch (response.statusCode) {
      401 || 403 => LocaleKeys.errorsCloudDenied,
      _ => LocaleKeys.errorsCloudWrite,
    };
    return key.tr(namedArgs: {'error': detail});
  }

  static CloudApp? _toApp(String id, Map<String, Object?> data) {
    final name = data['name'];
    final source = data['sourceLanguage'];
    if (name is! String || source is! String) {
      return null; // Written by a newer or broken client; skip it.
    }
    return CloudApp(
      id: id,
      name: name,
      sourceLanguage: source,
      targetLanguages: [
        for (final value in (data['targetLanguages'] as List? ?? const []))
          '$value',
      ],
      createdAt: _date(data['createdAt']),
      updatedAt: _date(data['updatedAt']),
      pushedAt: _date(data['pushedAt']),
      keyCount: (data['keyCount'] as num?)?.toInt() ?? 0,
      iconImage: data['iconImage'] as String?,
    );
  }

  static DateTime _date(Object? value) {
    if (value is DateTime) {
      return value;
    }
    if (value is String) {
      return DateTime.tryParse(value) ?? DateTime.fromMillisecondsSinceEpoch(0);
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }
}
