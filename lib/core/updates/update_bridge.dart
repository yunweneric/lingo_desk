import 'package:flutter/services.dart';

/// A downloaded update that has been unpacked, checked and put where the
/// swap can reach it.
class PreparedUpdate {
  const PreparedUpdate({
    required this.ok,
    this.stagedPath,
    this.version,
    this.code,
    this.detail,
    this.canRetryManually = false,
  });

  final bool ok;

  /// The staged `.app`, beside the installed one. Null when [ok] is false.
  final String? stagedPath;

  /// The version read back out of the staged bundle, rather than the one
  /// the release claimed. These agree in every ordinary case; when they do
  /// not, the bundle is what is about to be installed, so the bundle is
  /// what to report.
  final String? version;

  /// Why it failed, as a stable identifier the UI maps to a localised
  /// sentence. The native side also returns an English message, which is
  /// deliberately not shown — it goes in [detail] for a log.
  final String? code;

  /// The platform's own words, for diagnosis rather than display.
  final String? detail;

  /// True when the failure is one the user can work around by installing
  /// the disk image by hand — an unwritable install location, mostly. It
  /// decides whether the UI offers a download link or just an apology.
  final bool canRetryManually;

  static const PreparedUpdate failure = PreparedUpdate(
    ok: false,
    code: 'prepare_failed',
  );
}

/// Thin wrapper over `macos/Runner/UpdateChannel.swift`.
///
/// The download happens in Dart, where progress is easy to stream into a
/// bloc. Everything after it happens in Swift, because verifying a
/// checksum against a signature and atomically exchanging a running bundle
/// are both things only the platform can do honestly.
class UpdateBridge {
  const UpdateBridge._();

  static const MethodChannel _channel = MethodChannel(
    'com.lingodesk.app/updates',
  );

  /// Version, build and install location of the running bundle.
  ///
  /// Null off macOS, where there is no channel on the other end — callers
  /// fall back to `package_info_plus`.
  static Future<InstalledBundle?> bundle() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('bundle');
      if (result == null) {
        return null;
      }
      return InstalledBundle(
        version: result['version'] as String? ?? '',
        build: result['build'] as String? ?? '',
        bundlePath: result['bundlePath'] as String? ?? '',
        installWritable: result['installWritable'] as bool? ?? false,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Unpacks [zipPath], checks it, and stages it next to the installed
  /// app. Nothing is installed by this call.
  ///
  /// [expectedSha256] is the digest the release published for the asset.
  /// An unsigned build has nothing else to check against, so the native
  /// side refuses to stage without one.
  static Future<PreparedUpdate> prepare({
    required String zipPath,
    String? expectedSha256,
  }) async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'prepareUpdate',
        {'zipPath': zipPath, 'expectedSha256': expectedSha256},
      );
      if (result == null) {
        return PreparedUpdate.failure;
      }

      return PreparedUpdate(
        ok: result['ok'] as bool? ?? false,
        stagedPath: result['stagedPath'] as String?,
        version: result['version'] as String?,
        code: result['code'] as String?,
        detail: result['detail'] as String? ?? result['message'] as String?,
        canRetryManually: result['canRetryManually'] as bool? ?? false,
      );
    } on PlatformException catch (e) {
      return PreparedUpdate(
        ok: false,
        code: 'prepare_failed',
        detail: e.message,
      );
    } on MissingPluginException {
      return const PreparedUpdate(ok: false, code: 'unsupported_platform');
    }
  }

  /// Swaps the staged bundle into place and relaunches.
  ///
  /// On success this does not return in any meaningful sense: the app is
  /// asked to terminate while a detached helper waits for it to go and
  /// reopens the new copy. A returned failure therefore always describes
  /// something that did not work.
  static Future<PreparedUpdate> install(String stagedPath) async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'installUpdate',
        {'stagedPath': stagedPath},
      );
      if (result == null) {
        return const PreparedUpdate(ok: false, code: 'install_failed');
      }
      return PreparedUpdate(
        ok: result['ok'] as bool? ?? false,
        code: result['code'] as String?,
        detail: result['detail'] as String? ?? result['message'] as String?,
        canRetryManually: result['canRetryManually'] as bool? ?? true,
      );
    } on PlatformException catch (e) {
      return PreparedUpdate(
        ok: false,
        code: 'install_failed',
        detail: e.message,
        canRetryManually: true,
      );
    } on MissingPluginException {
      return const PreparedUpdate(ok: false, code: 'unsupported_platform');
    }
  }

  /// Throws away a staged bundle the user is not going to install.
  static Future<void> discard(String stagedPath) async {
    try {
      await _channel.invokeMethod<void>('discardUpdate', {
        'stagedPath': stagedPath,
      });
    } on PlatformException {
      // Housekeeping. The native side sweeps anything left behind at the
      // next launch, so a failure here costs nothing but disk until then.
    } on MissingPluginException {
      // Nothing was staged on a platform with no staging.
    }
  }
}

/// Where the running app is installed, and whether it can be replaced
/// there.
class InstalledBundle {
  const InstalledBundle({
    required this.version,
    required this.build,
    required this.bundlePath,
    required this.installWritable,
  });

  final String version;
  final String build;
  final String bundlePath;

  /// False when the app is running straight out of the disk image it
  /// arrived in, off a read-only volume, or from a folder this account may
  /// not write to. The UI has to say so rather than offering a button that
  /// cannot work.
  final bool installWritable;
}
