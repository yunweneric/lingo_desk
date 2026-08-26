import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../constants/github_repo.dart';
import 'app_version.dart';
import 'update_platform.dart';
import 'update_release.dart';

/// Why a check could not answer. Kept as a kind rather than a message so
/// the client stays free of localisation and the UI picks the wording.
enum UpdateFailure { offline, rateLimited, unexpected }

/// The answer to one lookup: a release, nothing to report, or a reason the
/// question could not be asked.
///
/// "No release" and "could not ask" are deliberately different. A
/// repository with no releases yet is an ordinary state that reads as up to
/// date; an unreachable GitHub has not answered at all, and saying "you are
/// up to date" on the strength of a failed request would be a lie.
class ReleaseLookup {
  const ReleaseLookup.found(UpdateRelease this.release)
    : failure = null,
      isEmpty = false;

  const ReleaseLookup.empty() : release = null, failure = null, isEmpty = true;

  const ReleaseLookup.failed(UpdateFailure this.failure)
    : release = null,
      isEmpty = false;

  final UpdateRelease? release;
  final UpdateFailure? failure;

  /// The repository answered, and has no release to offer.
  final bool isEmpty;
}

/// Reads the newest release from the GitHub Releases API.
///
/// It reads *releases*, not Actions artifacts: artifact downloads need an
/// authenticated token, while `releases/latest` is public and
/// unauthenticated — the same endpoint the landing page uses. There is
/// exactly one host in this file, and it is visible, which keeps the
/// promise the Updates pane makes about what leaves the machine.
class GitHubReleaseClient {
  GitHubReleaseClient({
    http.Client? client,
    this.apiBase = GithubRepo.api,
    UpdatePlatform? platform,
  }) : _client = client ?? http.Client(),
       platform = platform ?? UpdatePlatform.current,
       _ownsClient = client == null;

  final http.Client _client;

  /// Whether this instance made the HTTP client and so may close it. A
  /// client handed in from the service locator is shared with everything
  /// else in the app and is not this object's to shut down.
  final bool _ownsClient;

  /// Overridable so a release can be rehearsed against a scratch repository
  /// before it is published to the real one.
  final String apiBase;

  /// The build this machine can run. Injectable so a test can pretend to be
  /// Windows.
  final UpdatePlatform platform;

  static const Duration _timeout = Duration(seconds: 15);

  static const Map<String, String> _headers = {
    'Accept': 'application/vnd.github+json',
    'X-GitHub-Api-Version': '2022-11-28',
    // GitHub rejects requests without a User-Agent outright, so it is not
    // optional.
    'User-Agent': 'LingoDesk (updates)',
  };

  /// The newest published release, resolved against the running platform.
  Future<ReleaseLookup> latest() async {
    final http.Response response;
    try {
      response = await _client
          .get(Uri.parse('$apiBase/releases/latest'), headers: _headers)
          .timeout(_timeout);
    } on TimeoutException {
      return const ReleaseLookup.failed(UpdateFailure.offline);
    } on http.ClientException {
      return const ReleaseLookup.failed(UpdateFailure.offline);
    }

    // 404 is the ordinary state of a repository that has never published a
    // release. Nothing is wrong and nothing is newer.
    if (response.statusCode == 404) {
      return const ReleaseLookup.empty();
    }
    // 403 and 429 are the unauthenticated rate limit — 60 requests an hour
    // per IP. Not a bug, and not something the user can fix by retrying
    // immediately, so it gets to say so.
    if (response.statusCode == 403 || response.statusCode == 429) {
      return const ReleaseLookup.failed(UpdateFailure.rateLimited);
    }
    if (response.statusCode != 200) {
      return const ReleaseLookup.failed(UpdateFailure.unexpected);
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      return const ReleaseLookup.failed(UpdateFailure.unexpected);
    }
    if (decoded is! Map<String, dynamic>) {
      return const ReleaseLookup.failed(UpdateFailure.unexpected);
    }
    if (decoded['draft'] == true) {
      return const ReleaseLookup.empty();
    }

    final tag = decoded['tag_name'] as String? ?? '';
    final version = AppVersion.parse(tag);
    if (version == null) {
      // A tag this cannot order is a tag it must not act on.
      return const ReleaseLookup.empty();
    }

    final assets = <UpdateAsset>[];
    final rawAssets = decoded['assets'];
    if (rawAssets is List) {
      for (final entry in rawAssets) {
        if (entry is! Map<String, dynamic>) {
          continue;
        }
        final asset = UpdateAsset.fromJson(entry);
        if (asset != null) {
          assets.add(asset);
        }
      }
    }

    var installable = _firstWhere(
      assets,
      (asset) => platform.matchesInstallable(asset.filename),
    );
    final manual = _firstWhere(
      assets,
      (asset) => platform.matchesManual(asset.filename),
    );

    // GitHub only records `digest` for assets uploaded recently enough and
    // reports nothing at all for older releases, so it cannot be relied on.
    // The release workflow publishes a SHA256SUMS.txt alongside the
    // artifacts for exactly this reason: falling back to it means every
    // release has a digest whether or not GitHub happened to record one.
    if (installable != null && installable.sha256 == null) {
      final checksums = await _checksums(assets);
      installable = installable.withDigest(
        checksums[installable.filename.toLowerCase()],
      );
    }

    final name = (decoded['name'] as String?)?.trim();

    return ReleaseLookup.found(
      UpdateRelease(
        version: version,
        tag: tag,
        name: name == null || name.isEmpty ? tag : name,
        notes: (decoded['body'] as String? ?? '').trim(),
        notesUrl: decoded['html_url'] as String? ?? GithubRepo.releases,
        installable: installable,
        manual: manual,
        publishedAt: DateTime.tryParse(
          decoded['published_at'] as String? ?? '',
        ),
        isPrerelease: decoded['prerelease'] == true,
      ),
    );
  }

  /// Reads the release's `SHA256SUMS.txt`, keyed by lowercased filename.
  ///
  /// Empty when there is no such asset or it cannot be fetched. The caller
  /// treats a missing digest as "no integrity check available", which the
  /// native side refuses to install on for an unsigned build.
  Future<Map<String, String>> _checksums(List<UpdateAsset> assets) async {
    final sums = _firstWhere(
      assets,
      (asset) => asset.filename.toLowerCase() == 'sha256sums.txt',
    );
    if (sums == null) {
      return const {};
    }

    final http.Response response;
    try {
      response = await _client
          .get(Uri.parse(sums.downloadUrl), headers: _headers)
          .timeout(_timeout);
    } on TimeoutException {
      return const {};
    } on http.ClientException {
      return const {};
    }
    if (response.statusCode != 200) {
      return const {};
    }

    final digests = <String, String>{};
    for (final line in const LineSplitter().convert(response.body)) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 2) {
        continue;
      }
      final hex = parts.first.toLowerCase();
      if (hex.length != 64) {
        continue;
      }
      // `sha256sum` writes ` *name` for a binary read; the star is not part
      // of the filename.
      final name = parts.last.replaceFirst(RegExp(r'^\*'), '').toLowerCase();
      digests[name] = hex;
    }
    return digests;
  }

  static UpdateAsset? _firstWhere(
    List<UpdateAsset> assets,
    bool Function(UpdateAsset asset) matches,
  ) {
    for (final asset in assets) {
      if (matches(asset)) {
        return asset;
      }
    }
    return null;
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
