import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../preferences/app_preferences.dart';
import '../utils/file_writer_stub.dart'
    if (dart.library.io) '../utils/file_writer_io.dart';
import 'app_version.dart';
import 'github_release_client.dart';
import 'update_bridge.dart';
import 'update_platform.dart';
import 'update_release.dart';

/// Why a check produced nothing to install.
enum UpdateCheckOutcome {
  /// A newer release exists. [UpdateCheckResult.release] is set.
  available,

  /// Asked, and this is the newest there is.
  upToDate,

  /// Did not ask: the user turned automatic checks off, or the last check
  /// was recent enough that asking again would be noise.
  skipped,

  /// Asked and could not tell — offline, rate-limited, GitHub down.
  unreachable,
}

class UpdateCheckResult {
  const UpdateCheckResult(this.outcome, {this.release, this.failure});

  final UpdateCheckOutcome outcome;
  final UpdateRelease? release;

  /// Set only when [outcome] is [UpdateCheckOutcome.unreachable].
  final UpdateFailure? failure;
}

/// Where a finished download ended up, and what can be done with it.
class DownloadedUpdate {
  const DownloadedUpdate({required this.path, required this.installable});

  final String path;

  /// True when the file is the archive the native installer can verify and
  /// swap in; false when it is the build the user runs themselves.
  final bool installable;
}

/// Finding, fetching and handing off an update.
///
/// The split between this and `macos/Runner/Updater.swift` is deliberate:
/// everything up to and including "there is a file on disk" happens here,
/// because that is where progress can be streamed into a bloc; everything
/// from "is this file real" onwards happens natively, because verifying a
/// download and exchanging a running bundle are not things Dart can do
/// truthfully.
///
/// On Windows and Android there is no native half. The build lands in the
/// Downloads folder and the user runs it, which is the only honest option
/// while those builds ship unsigned.
class UpdateService {
  UpdateService({
    required AppPreferences preferences,
    GitHubReleaseClient? client,
    http.Client? httpClient,
    UpdatePlatform? platform,
    String? currentVersion,
  }) : _preferences = preferences,
       platform = platform ?? UpdatePlatform.current,
       _http = httpClient ?? http.Client(),
       _ownsHttp = httpClient == null,
       _currentVersion = currentVersion,
       _client =
           client ??
           GitHubReleaseClient(client: httpClient, platform: platform);

  final AppPreferences _preferences;
  final GitHubReleaseClient _client;
  final http.Client _http;

  /// See [GitHubReleaseClient]: a client from the service locator is shared
  /// and is not this object's to close.
  final bool _ownsHttp;

  /// The build this machine can run. Injectable so a test can pretend to
  /// be Windows.
  final UpdatePlatform platform;

  /// How stale a check has to be before a background trigger repeats it.
  static const Duration checkInterval = Duration(hours: 24);

  static const Duration _timeout = Duration(seconds: 20);

  String? _currentVersion;
  bool? _canInstallInPlace;

  /// The scratch directory a download is written into, tracked so a
  /// cancelled or failed attempt can be swept even though it never
  /// produced a usable file.
  String? _workDirectory;
  DownloadedUpdate? _downloaded;
  String? _staged;
  bool _cancelled = false;

  /// The running app's version, e.g. `1.0.4`.
  ///
  /// Read from the installed bundle on macOS, where an in-place update has
  /// replaced the app underneath a `package_info_plus` cache that would
  /// otherwise still be reporting the version this process started as.
  Future<String> currentVersion() async {
    final cached = _currentVersion;
    if (cached != null) {
      return cached;
    }
    if (platform == UpdatePlatform.macos) {
      final bundle = await UpdateBridge.bundle();
      final version = bundle?.version;
      if (version != null && version.isNotEmpty) {
        return _currentVersion = version;
      }
    }
    final info = await PackageInfo.fromPlatform();
    return _currentVersion = info.version;
  }

  /// Whether the app is installed somewhere it can replace itself.
  ///
  /// False while running from a disk image or a read-only volume, which is
  /// the one case where an in-place install would fail after the download
  /// rather than before it.
  Future<bool> canInstallInPlace() async {
    final cached = _canInstallInPlace;
    if (cached != null) {
      return cached;
    }
    if (!platform.supportsInPlaceInstall) {
      return _canInstallInPlace = false;
    }
    final bundle = await UpdateBridge.bundle();
    return _canInstallInPlace = bundle?.installWritable ?? false;
  }

  /// What a download of [release] would fetch, given where the app is
  /// installed.
  Future<UpdateAsset?> assetFor(UpdateRelease release) async =>
      release.assetFor(inPlace: await canInstallInPlace());

  /// Asks GitHub whether there is anything newer.
  ///
  /// [manual] bypasses both gates — the user pressing a button has said
  /// what they want more clearly than a preference can.
  Future<UpdateCheckResult> check({bool manual = false}) async {
    if (!manual) {
      if (!_preferences.updateChecksEnabled) {
        return const UpdateCheckResult(UpdateCheckOutcome.skipped);
      }
      final last = _preferences.lastUpdateCheckAt;
      if (last != null && DateTime.now().difference(last) < checkInterval) {
        return const UpdateCheckResult(UpdateCheckOutcome.skipped);
      }
    }

    final installed =
        AppVersion.parse(await currentVersion()) ?? const AppVersion(0, 0, 0);
    final lookup = await _client.latest();

    if (lookup.failure != null) {
      // A failed check has not checked, so the timestamp is left alone: a
      // flaky minute should not suppress the retry for a day.
      return UpdateCheckResult(
        UpdateCheckOutcome.unreachable,
        failure: lookup.failure,
      );
    }

    await _preferences.setLastUpdateCheckAt(DateTime.now());

    final release = lookup.release;
    if (release == null || release.version <= installed) {
      return UpdateCheckResult(UpdateCheckOutcome.upToDate, release: release);
    }
    return UpdateCheckResult(UpdateCheckOutcome.available, release: release);
  }

  /// Fetches the build for this platform, reporting bytes as they land.
  ///
  /// The swappable archive goes to a scratch folder the native side unpacks
  /// from; everything else goes to the user's Downloads, because they are
  /// the one who will run it. Throws [UpdateDownloadException] when the
  /// file cannot be fetched or written.
  Future<DownloadedUpdate> download(
    UpdateRelease release, {
    void Function(int received, int total)? onProgress,
  }) async {
    final inPlace = await canInstallInPlace();
    final asset = release.assetFor(inPlace: inPlace);
    if (asset == null) {
      throw const UpdateDownloadException('no_asset');
    }
    final installable = inPlace && identical(asset, release.installable);

    await discard();
    _cancelled = false;

    final String folder;
    if (installable) {
      final scratch = await createTemporaryDirectory('lingodesk-update-');
      if (scratch == null) {
        throw const UpdateDownloadException('no_scratch_folder');
      }
      _workDirectory = scratch;
      folder = scratch;
    } else {
      final downloads = await downloadsDirectoryPath();
      if (downloads == null) {
        throw const UpdateDownloadException('no_downloads_folder');
      }
      folder = downloads;
    }

    // A failure or a cancel from here on leaves a scratch folder behind,
    // and this app has no business littering the temp directory with tens
    // of megabytes nobody asked for.
    final Uint8List bytes;
    try {
      bytes = await _fetch(asset, onProgress: onProgress);
      if (_cancelled) {
        throw const UpdateDownloadException('cancelled');
      }
    } on UpdateDownloadException {
      await _sweepScratch();
      rethrow;
    }

    final path = '$folder${pathSeparator()}${asset.filename}';
    try {
      await writeBytes(path, bytes);
    } on Exception catch (e) {
      await _sweepScratch();
      throw UpdateDownloadException('$e');
    }

    final result = DownloadedUpdate(path: path, installable: installable);
    _downloaded = result;
    return result;
  }

  /// Streams [asset] into memory, reporting progress against the size the
  /// release published.
  ///
  /// In memory rather than straight to disk: the archive is tens of
  /// megabytes, the write is one call, and holding it briefly is what lets
  /// this file stay free of `dart:io` and so keep compiling for web.
  Future<Uint8List> _fetch(
    UpdateAsset asset, {
    void Function(int received, int total)? onProgress,
  }) async {
    final request = http.Request('GET', Uri.parse(asset.downloadUrl));
    final http.StreamedResponse response;
    try {
      response = await _http.send(request).timeout(_timeout);
    } on TimeoutException {
      throw const UpdateDownloadException('timeout');
    } on http.ClientException catch (e) {
      throw UpdateDownloadException(e.message);
    }

    if (response.statusCode != 200) {
      throw UpdateDownloadException('http_${response.statusCode}');
    }

    // The release asset carries its own size, so a redirect that drops
    // Content-Length still leaves a total to divide by.
    final total = asset.sizeInBytes > 0
        ? asset.sizeInBytes
        : (response.contentLength ?? 0);
    final builder = BytesBuilder(copy: false);
    try {
      await for (final chunk in response.stream.timeout(_timeout)) {
        if (_cancelled) {
          throw const UpdateDownloadException('cancelled');
        }
        builder.add(chunk);
        onProgress?.call(builder.length, total);
      }
    } on TimeoutException {
      throw const UpdateDownloadException('stalled');
    } on http.ClientException catch (e) {
      throw UpdateDownloadException(e.message);
    }
    return builder.takeBytes();
  }

  /// Stops an in-flight download at the next chunk.
  void cancelDownload() {
    _cancelled = true;
  }

  Future<void> _sweepScratch() async {
    final scratch = _workDirectory;
    _workDirectory = null;
    if (scratch != null) {
      await deletePath(scratch);
    }
  }

  /// Hands the downloaded archive to the native side to be checked and
  /// staged.
  Future<PreparedUpdate> prepare(UpdateRelease release) async {
    final downloaded = _downloaded;
    if (downloaded == null || !downloaded.installable) {
      return const PreparedUpdate(ok: false, code: 'unreadable_download');
    }

    final prepared = await UpdateBridge.prepare(
      zipPath: downloaded.path,
      expectedSha256: release.installable?.sha256,
    );
    if (prepared.ok) {
      _staged = prepared.stagedPath;
    }
    return prepared;
  }

  /// Swaps the staged bundle in and relaunches. On success the app is
  /// already on its way out.
  Future<PreparedUpdate> install() async {
    final staged = _staged;
    if (staged == null) {
      return const PreparedUpdate(ok: false, code: 'missing_staged');
    }
    return UpdateBridge.install(staged);
  }

  /// Opens the folder holding a finished download.
  Future<void> reveal(String path) => revealInFileManager(path);

  /// Throws away the download and anything staged from it.
  Future<void> discard() async {
    cancelDownload();

    final staged = _staged;
    _staged = null;
    if (staged != null) {
      await UpdateBridge.discard(staged);
    }

    final downloaded = _downloaded;
    _downloaded = null;

    final scratch = _workDirectory;
    _workDirectory = null;
    if (scratch != null) {
      await deletePath(scratch);
    } else if (downloaded != null && downloaded.installable) {
      await deletePath(downloaded.path);
    }
    // A build written into Downloads is the user's file now, and deleting
    // it behind them would be the app tidying away something they asked
    // for.
  }

  /// Records that this release should stop being offered.
  Future<void> skip(UpdateRelease release) async {
    await _preferences.setSkippedUpdateVersion(release.tag);
    await discard();
  }

  bool isSkipped(UpdateRelease release) =>
      _preferences.skippedUpdateVersion == release.tag;

  bool get automaticChecks => _preferences.updateChecksEnabled;

  Future<void> setAutomaticChecks(bool enabled) =>
      _preferences.setUpdateChecksEnabled(enabled);

  DateTime? get lastCheckedAt => _preferences.lastUpdateCheckAt;

  void dispose() {
    _client.close();
    if (_ownsHttp) {
      _http.close();
    }
  }
}

/// A download that could not be fetched or written. [reason] is a
/// developer-facing detail; the UI shows its own localised message.
class UpdateDownloadException implements Exception {
  const UpdateDownloadException(this.reason);

  final String reason;

  @override
  String toString() => 'UpdateDownloadException: $reason';
}
