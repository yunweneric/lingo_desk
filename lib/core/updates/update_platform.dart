import 'package:flutter/foundation.dart';

/// The build of a release this machine can actually run, and how far the
/// app is allowed to take installing it.
///
/// Mirrors what `.github/workflows/release.yml` attaches to a tag. Linux,
/// iOS and web have no published build, so they resolve to [unsupported]
/// and the card sends those users to the releases page instead of offering
/// a file that does not exist.
enum UpdatePlatform {
  macos('macOS'),
  windows('Windows'),
  android('Android'),
  unsupported('');

  const UpdatePlatform(this.label);

  /// Shown when a release carries nothing for this platform.
  final String label;

  bool get hasBuild => this != UpdatePlatform.unsupported;

  /// Whether the app can verify a download and exchange itself for it.
  ///
  /// macOS only, and not for want of ambition: replacing a running bundle
  /// is one atomic `renamex_np` there, while on Windows the running `.exe`
  /// is locked by the loader and on Android only the package installer may
  /// write an app. Both of those are handed to the user as a download they
  /// run themselves, which is what this app has always done.
  bool get supportsInPlaceInstall => this == UpdatePlatform.macos;

  /// What the running app is. Web is deliberately unsupported: the landing
  /// page is the only web target and it has its own download section.
  static UpdatePlatform get current {
    if (kIsWeb) {
      return UpdatePlatform.unsupported;
    }
    return switch (defaultTargetPlatform) {
      TargetPlatform.macOS => UpdatePlatform.macos,
      TargetPlatform.windows => UpdatePlatform.windows,
      TargetPlatform.android => UpdatePlatform.android,
      _ => UpdatePlatform.unsupported,
    };
  }

  /// Whether [filename] is the archive the in-place installer swaps in.
  ///
  /// The macOS zip is a `ditto` archive of the `.app`, which is the only
  /// form that preserves the framework symlinks a code signature seals.
  /// The name is anchored on `-macos.zip` so the Windows portable ZIP in
  /// the same release can never be mistaken for it.
  bool matchesInstallable(String filename) {
    if (!supportsInPlaceInstall) {
      return false;
    }
    final name = filename.toLowerCase();
    if (name.contains('debug')) {
      return false;
    }
    return name.endsWith('-macos.zip');
  }

  /// Whether [filename] is the build a person downloads and runs by hand.
  ///
  /// The Play bundle and any debug artifact are rejected: neither is
  /// something to hand a user. Windows takes the installer rather than the
  /// portable ZIP, since the installer is what an update should replace.
  bool matchesManual(String filename) {
    final name = filename.toLowerCase();
    if (name.contains('debug') || name.endsWith('.aab')) {
      return false;
    }
    return switch (this) {
      UpdatePlatform.macos => name.endsWith('.dmg'),
      UpdatePlatform.windows => name.endsWith('.exe'),
      UpdatePlatform.android => name.endsWith('.apk'),
      UpdatePlatform.unsupported => false,
    };
  }
}
