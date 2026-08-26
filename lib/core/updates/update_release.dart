import 'app_version.dart';

/// One file attached to a release.
class UpdateAsset {
  const UpdateAsset({
    required this.filename,
    required this.downloadUrl,
    required this.sizeInBytes,
    this.sha256,
  });

  final String filename;
  final String downloadUrl;

  /// Content length as GitHub reports it, so a progress bar is determinate
  /// from the first byte rather than after the first response header — the
  /// asset URL redirects to object storage and that first response carries
  /// no body length at all.
  final int sizeInBytes;

  /// The asset digest, without any `sha256:` prefix.
  ///
  /// Null when neither GitHub's own `digest` field nor the release's
  /// `SHA256SUMS.txt` mentions the file. Integrity only — it arrives over
  /// the same connection as the download, so it catches a truncated or
  /// corrupted transfer, not an attacker. On a signed build the signature
  /// check in `Updater.swift` is what establishes trust; on the unsigned
  /// builds this repository publishes, the digest is all there is, which is
  /// why the native side refuses to install without one.
  final String? sha256;

  /// Human size, e.g. `22.0 MB`.
  String get readableSize {
    final megabytes = sizeInBytes / (1024 * 1024);
    if (megabytes < 1) {
      return '${(sizeInBytes / 1024).round()} KB';
    }
    return '${megabytes.toStringAsFixed(1)} MB';
  }

  static UpdateAsset? fromJson(Map<String, dynamic> json) {
    final filename = json['name'] as String?;
    final downloadUrl = json['browser_download_url'] as String?;
    if (filename == null || downloadUrl == null) {
      return null;
    }
    return UpdateAsset(
      filename: filename,
      downloadUrl: downloadUrl,
      sizeInBytes: (json['size'] as num?)?.toInt() ?? 0,
      sha256: normaliseDigest(json['digest'] as String?),
    );
  }

  /// GitHub reports digests as `sha256:abc123…`; the native side wants the
  /// bare hex.
  static String? normaliseDigest(String? raw) {
    if (raw == null) {
      return null;
    }
    const prefix = 'sha256:';
    final trimmed = raw.trim().toLowerCase();
    final hex = trimmed.startsWith(prefix)
        ? trimmed.substring(prefix.length)
        : trimmed;
    return hex.length == 64 ? hex : null;
  }

  UpdateAsset withDigest(String? digest) => UpdateAsset(
    filename: filename,
    downloadUrl: downloadUrl,
    sizeInBytes: sizeInBytes,
    sha256: digest ?? sha256,
  );

  @override
  bool operator ==(Object other) =>
      other is UpdateAsset &&
      other.filename == filename &&
      other.downloadUrl == downloadUrl &&
      other.sizeInBytes == sizeInBytes &&
      other.sha256 == sha256;

  @override
  int get hashCode => Object.hash(filename, downloadUrl, sizeInBytes, sha256);
}

/// One published release, reduced to the parts the updater acts on.
///
/// A macOS release carries two artifacts: a `.dmg` for someone installing
/// by hand, and a `ditto` archive of the `.app` for this updater. The zip
/// is what gets downloaded for an in-place install — a disk image would
/// have to be mounted, copied out of and unmounted, which is three more
/// things to fail for no gain.
class UpdateRelease {
  const UpdateRelease({
    required this.version,
    required this.tag,
    required this.name,
    required this.notes,
    required this.notesUrl,
    this.installable,
    this.manual,
    this.publishedAt,
    this.isPrerelease = false,
  });

  final AppVersion version;

  /// The git tag, as published — `v1.0.5`. Kept verbatim for the "skipped
  /// version" record, so the comparison there is a string equality on the
  /// same value the API returned rather than a re-derivation.
  final String tag;

  /// The release title. Falls back to the tag when GitHub has none.
  final String name;

  /// The release body, as written. Markdown, rendered as plain text — a
  /// markdown dependency to show three bullet points would not pay for
  /// itself.
  final String notes;

  /// The release page, used for the notes link and as the fallback when
  /// this platform has no attached build.
  final String notesUrl;

  /// The archive the in-place installer swaps in, when this platform has
  /// one and the release published it.
  final UpdateAsset? installable;

  /// The build the user downloads and runs themselves — the disk image on
  /// macOS, the installer on Windows, the APK on Android. Offered as the
  /// way out whenever the in-place install cannot proceed.
  final UpdateAsset? manual;

  final DateTime? publishedAt;

  final bool isPrerelease;

  /// Whether this release carries anything the running platform can use.
  bool get hasBuild => installable != null || manual != null;

  /// What a download should fetch.
  ///
  /// [inPlace] is whether the app is actually able to replace itself where
  /// it is installed — false while running from a disk image, and on every
  /// platform but macOS. When it cannot, the hand-installed build is the
  /// only thing worth fetching, and the archive is a file the user would
  /// have no way to use.
  UpdateAsset? assetFor({required bool inPlace}) =>
      inPlace ? (installable ?? manual) : (manual ?? installable);

  @override
  bool operator ==(Object other) =>
      other is UpdateRelease &&
      other.version == version &&
      other.tag == tag &&
      other.name == name &&
      other.notes == notes &&
      other.notesUrl == notesUrl &&
      other.installable == installable &&
      other.manual == manual &&
      other.publishedAt == publishedAt &&
      other.isPrerelease == isPrerelease;

  @override
  int get hashCode => Object.hash(
    version,
    tag,
    name,
    notes,
    notesUrl,
    installable,
    manual,
    publishedAt,
    isPrerelease,
  );
}
