import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/constants/github_repo.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/theme/lingo_desk_theme.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../../core/updates/export.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/utils/external_link.dart';
import '../../../../core/widgets/lingo_desk_icon.dart';
import '../../../../core/widgets/workspace_card.dart';
import '../../../../core/widgets/workspace_scaffold.dart';

/// Whether a newer LingoDesk has been published, and the way to get it.
///
/// The check reads the repository's newest *release*, which is what the
/// release workflow attaches builds to. On macOS the app can verify the
/// download and exchange itself for it; everywhere else the build lands in
/// the Downloads folder and the user runs it, which is the only honest
/// option while those builds ship unsigned.
class SettingsUpdatesCard extends StatelessWidget {
  const SettingsUpdatesCard({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<UpdateBloc, UpdateState>(
      builder: (context, state) {
        final tokens = LingoDeskTokens.of(context);

        return WorkspaceSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WorkspaceCardHeader(
                title: LocaleKeys.navUpdates.tr(),
                subtitle: LocaleKeys.settingsUpdatesSubtitle.tr(),
                icon: HugeIcons.strokeRoundedCloudDownload,
              ),
              const SizedBox(height: 22),
              _StatusBlock(state: state),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: state.isBusy
                        ? null
                        : () => context.read<UpdateBloc>().add(
                            const CheckForUpdates(manual: true),
                          ),
                    icon: const LingoDeskIcon(
                      HugeIcons.strokeRoundedRefresh,
                      color: Colors.white,
                      size: 17,
                    ),
                    label: Text(
                      state.status == UpdateStatus.upToDate
                          ? LocaleKeys.settingsUpdatesCheckAgain.tr()
                          : LocaleKeys.settingsUpdatesCheck.tr(),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => openExternalUrl(GithubRepo.releases),
                    icon: LingoDeskIcon(
                      HugeIcons.strokeRoundedGithub,
                      color: tokens.muted,
                      size: 17,
                    ),
                    label: Text(LocaleKeys.landingReleasesOnGithub.tr()),
                  ),
                ],
              ),
              if (state.currentVersion.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  _versionLine(state),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: tokens.muted,
                    fontSize: 12,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Divider(color: tokens.border, height: 1),
              const SizedBox(height: 16),
              _AutomaticChecksRow(enabled: state.automaticChecks),
            ],
          ),
        );
      },
    );
  }

  /// The running version, and when the app last managed to ask about it.
  static String _versionLine(UpdateState state) {
    final current = LocaleKeys.settingsUpdatesCurrent.tr(
      namedArgs: {'version': state.currentVersion},
    );
    final at = state.lastCheckedAt;
    final checked = at == null
        ? LocaleKeys.settingsUpdatesNeverChecked.tr()
        : LocaleKeys.settingsUpdatesLastChecked.tr(
            namedArgs: {'when': DateFormatter.relative(at).toLowerCase()},
          );
    return '$current $checked';
  }
}

/// The daily check, and exactly what it sends.
class _AutomaticChecksRow extends StatelessWidget {
  const _AutomaticChecksRow({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                LocaleKeys.settingsUpdatesAutoTitle.tr(),
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontSize: 14),
              ),
              const SizedBox(height: 4),
              Text(
                LocaleKeys.settingsUpdatesAutoDetail.tr(),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: tokens.muted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Switch(
          value: enabled,
          onChanged: (value) =>
              context.read<UpdateBloc>().add(SetAutomaticChecks(value)),
        ),
      ],
    );
  }
}

/// The part that changes with the check: a line of prose, and — when there
/// is something to install — the release beside it.
class _StatusBlock extends StatelessWidget {
  const _StatusBlock({required this.state});

  final UpdateState state;

  @override
  Widget build(BuildContext context) {
    if (state.hasUpdate) {
      return _ReleaseBlock(state: state);
    }

    return switch (state.status) {
      UpdateStatus.idle || UpdateStatus.checking => _Line(
        icon: HugeIcons.strokeRoundedCloudDownload,
        message: LocaleKeys.settingsUpdatesChecking.tr(),
      ),
      UpdateStatus.upToDate => _Line(
        icon: HugeIcons.strokeRoundedCheckmarkCircle02,
        message: LocaleKeys.settingsUpdatesUpToDate.tr(),
        tone: _Tone.good,
      ),
      UpdateStatus.noBuild => _Line(
        icon: HugeIcons.strokeRoundedAlert02,
        message: LocaleKeys.settingsUpdatesNoBuild.tr(
          namedArgs: {'platform': UpdatePlatform.current.label},
        ),
        link: (
          LocaleKeys.settingsUpdatesNotes.tr(),
          state.release?.notesUrl ?? GithubRepo.releases,
        ),
      ),
      UpdateStatus.failed => _FailureBlock(state: state),
      // Every remaining status implies a release, and so was handled by
      // `hasUpdate` above; reaching here means one arrived without one.
      _ => const SizedBox.shrink(),
    };
  }
}

/// A refusal, with a way out where there is one.
class _FailureBlock extends StatelessWidget {
  const _FailureBlock({required this.state});

  final UpdateState state;

  @override
  Widget build(BuildContext context) {
    final manual = state.release?.manual;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Line(
          icon: HugeIcons.strokeRoundedAlert02,
          message: describe(state),
          tone: _Tone.bad,
        ),
        // Only when installing by hand would actually work. An offer to
        // download the disk image after a rejected checksum would be an
        // offer to install the thing that just failed its check.
        if (state.canRetryManually && manual != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 28),
            child: TextButton.icon(
              onPressed: () => openExternalUrl(manual.downloadUrl),
              icon: const LingoDeskIcon(
                HugeIcons.strokeRoundedDownload04,
                size: 17,
              ),
              label: Text(LocaleKeys.settingsUpdatesDownloadManual.tr()),
            ),
          ),
      ],
    );
  }

  /// One sentence for whatever went wrong.
  ///
  /// The native side returns a stable code rather than a message so the
  /// wording is chosen here, in the interface language. An unrecognised
  /// code falls through to the general apology rather than surfacing an
  /// identifier nobody can act on.
  static String describe(UpdateState state) {
    final failure = state.checkFailure;
    if (failure != null) {
      return switch (failure) {
        UpdateFailure.offline => LocaleKeys.settingsUpdatesFailedOffline.tr(),
        UpdateFailure.rateLimited =>
          LocaleKeys.settingsUpdatesFailedRateLimited.tr(),
        UpdateFailure.unexpected =>
          LocaleKeys.settingsUpdatesFailedUnexpected.tr(),
      };
    }

    return switch (state.errorCode) {
      'download_failed' => LocaleKeys.settingsUpdatesDownloadFailed.tr(),
      'hash_mismatch' ||
      'unverifiable' => LocaleKeys.settingsUpdatesErrorChecksum.tr(),
      'unpack_failed' => LocaleKeys.settingsUpdatesErrorUnpack.tr(),
      'no_app_in_archive' ||
      'no_info_plist' ||
      'wrong_bundle_id' => LocaleKeys.settingsUpdatesErrorNotOurApp.tr(),
      'not_newer' => LocaleKeys.settingsUpdatesErrorNotNewer.tr(),
      'signature_rejected' ||
      'gatekeeper_rejected' ||
      'unsigned' ||
      'requirement_failed' => LocaleKeys.settingsUpdatesErrorRejected.tr(),
      'stage_unwritable' ||
      'swap_unwritable' => LocaleKeys.settingsUpdatesErrorUnwritable.tr(),
      'cross_volume' => LocaleKeys.settingsUpdatesErrorMoved.tr(),
      'relaunch_failed' => LocaleKeys.settingsUpdatesErrorRestart.tr(),
      'missing_staged' ||
      'unreadable_download' => LocaleKeys.settingsUpdatesErrorMissing.tr(),
      _ => LocaleKeys.settingsUpdatesErrorGeneric.tr(),
    };
  }
}

/// A newer release, and the one button that moves it forward.
class _ReleaseBlock extends StatelessWidget {
  const _ReleaseBlock({required this.state});

  final UpdateState state;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final release = state.release!;
    final asset = release.assetFor(inPlace: state.canInstallInPlace);
    // Whether this particular download ends in the app replacing itself, as
    // opposed to a file the user opens. Both halves matter: a read-only
    // install location rules it out, and so does a release that published
    // no archive to swap in.
    final swapsItself = state.canInstallInPlace && identical(
      asset,
      release.installable,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LingoDeskIcon(
              HugeIcons.strokeRoundedRocket01,
              color: tokens.accent,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    LocaleKeys.settingsUpdatesAvailable.tr(
                      namedArgs: {'version': release.version.display},
                    ),
                    style: Theme.of(
                      context,
                    ).textTheme.titleLarge?.copyWith(fontSize: 15),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _subtitle(state, asset),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: tokens.muted,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (release.notes.isNotEmpty) ...[
          const SizedBox(height: 14),
          // Plain text, deliberately. Release notes are a handful of bullet
          // points, and a markdown renderer to set them in bold would be a
          // dependency bigger than the feature it serves.
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 160),
            child: SingleChildScrollView(
              child: Text(
                release.notes,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: tokens.muted,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ),
          ),
        ],
        if (state.status == UpdateStatus.downloading ||
            state.status == UpdateStatus.verifying) ...[
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: state.progress,
              minHeight: 6,
              backgroundColor: tokens.active,
            ),
          ),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _action(context, state, asset),
            if (state.status == UpdateStatus.downloading)
              TextButton(
                onPressed: () =>
                    context.read<UpdateBloc>().add(const CancelDownload()),
                child: Text(LocaleKeys.commonCancel.tr()),
              )
            else if (state.status == UpdateStatus.available)
              TextButton(
                onPressed: () =>
                    context.read<UpdateBloc>().add(const SkipThisVersion()),
                child: Text(LocaleKeys.settingsUpdatesSkip.tr()),
              ),
            if (state.status == UpdateStatus.downloaded)
              TextButton.icon(
                onPressed: () =>
                    context.read<UpdateBloc>().add(const RevealDownload()),
                icon: LingoDeskIcon(
                  HugeIcons.strokeRoundedFolderOpen,
                  color: tokens.muted,
                  size: 17,
                ),
                label: Text(LocaleKeys.settingsUpdatesReveal.tr()),
              ),
            if (asset != null && state.status == UpdateStatus.available)
              TextButton.icon(
                onPressed: () => openExternalUrl(asset.downloadUrl),
                icon: LingoDeskIcon(
                  HugeIcons.strokeRoundedGlobe02,
                  color: tokens.muted,
                  size: 17,
                ),
                label: Text(LocaleKeys.settingsUpdatesBrowser.tr()),
              ),
            TextButton.icon(
              onPressed: () => openExternalUrl(release.notesUrl),
              icon: LingoDeskIcon(
                HugeIcons.strokeRoundedNote01,
                color: tokens.muted,
                size: 17,
              ),
              label: Text(LocaleKeys.settingsUpdatesNotes.tr()),
            ),
          ],
        ),
        // The Gatekeeper warning only applies to a file the user opens
        // themselves. An in-place install clears the quarantine flag on the
        // way through, so promising a confirmation dialog that will not
        // appear would be the app misdescribing its own behaviour.
        if (!swapsItself) ...[
          const SizedBox(height: 14),
          Text(
            [
              if (UpdatePlatform.current.supportsInPlaceInstall &&
                  !state.canInstallInPlace)
                LocaleKeys.settingsUpdatesManualOnly.tr(),
              LocaleKeys.settingsUpdatesUnsigned.tr(),
            ].join(' '),
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: tokens.muted, fontSize: 12),
          ),
        ],
      ],
    );
  }

  static Widget _action(
    BuildContext context,
    UpdateState state,
    UpdateAsset? asset,
  ) {
    final bloc = context.read<UpdateBloc>();

    return switch (state.status) {
      UpdateStatus.available => FilledButton.icon(
        onPressed: asset == null
            ? null
            : () => bloc.add(const DownloadUpdate()),
        icon: const LingoDeskIcon(
          HugeIcons.strokeRoundedDownload04,
          color: Colors.white,
          size: 17,
        ),
        label: Text(
          LocaleKeys.settingsUpdatesDownload.tr(
            namedArgs: {'size': asset?.readableSize ?? '—'},
          ),
        ),
      ),
      UpdateStatus.downloading => FilledButton(
        onPressed: null,
        child: Text(LocaleKeys.settingsUpdatesDownloading.tr()),
      ),
      UpdateStatus.verifying => FilledButton(
        onPressed: null,
        child: Text(LocaleKeys.settingsUpdatesVerifying.tr()),
      ),
      UpdateStatus.readyToInstall => FilledButton.icon(
        onPressed: () => bloc.add(const InstallUpdate()),
        icon: const LingoDeskIcon(
          HugeIcons.strokeRoundedRocket01,
          color: Colors.white,
          size: 17,
        ),
        label: Text(LocaleKeys.settingsUpdatesInstall.tr()),
      ),
      UpdateStatus.installing => FilledButton(
        onPressed: null,
        child: Text(LocaleKeys.settingsUpdatesInstalling.tr()),
      ),
      _ => const SizedBox.shrink(),
    };
  }

  static String _subtitle(UpdateState state, UpdateAsset? asset) {
    return switch (state.status) {
      UpdateStatus.downloading when state.totalBytes > 0 =>
        LocaleKeys.settingsUpdatesProgress.tr(
          namedArgs: {
            'received': _bytes(state.receivedBytes),
            'total': _bytes(state.totalBytes),
          },
        ),
      UpdateStatus.downloading => LocaleKeys.settingsUpdatesDownloading.tr(),
      UpdateStatus.verifying => LocaleKeys.settingsUpdatesVerifying.tr(),
      UpdateStatus.readyToInstall => LocaleKeys.settingsUpdatesReady.tr(),
      UpdateStatus.installing => LocaleKeys.settingsUpdatesInstalling.tr(),
      UpdateStatus.downloaded => LocaleKeys.settingsUpdatesSaved.tr(),
      _ => asset?.filename ?? '',
    };
  }

  static String _bytes(int value) {
    final megabytes = value / (1024 * 1024);
    if (megabytes < 1) {
      return '${(value / 1024).round()} KB';
    }
    return '${megabytes.toStringAsFixed(1)} MB';
  }
}

enum _Tone { neutral, good, bad }

/// One icon and one sentence, optionally followed by a link.
class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.message,
    this.tone = _Tone.neutral,
    this.link,
  });

  final List<List<dynamic>> icon;
  final String message;
  final _Tone tone;

  /// Label and URL of a link shown under the message.
  final (String, String)? link;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final color = switch (tone) {
      _Tone.neutral => tokens.muted,
      _Tone.good => LingoDeskColors.complete,
      _Tone.bad => LingoDeskColors.error,
    };
    final target = link;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LingoDeskIcon(icon, color: color, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: tokens.foreground,
                  fontSize: 13.5,
                ),
              ),
              if (target != null)
                TextButton(
                  onPressed: () => openExternalUrl(target.$2),
                  child: Text(target.$1),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
