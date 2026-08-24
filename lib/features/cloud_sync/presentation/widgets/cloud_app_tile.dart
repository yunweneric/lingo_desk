import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/localization/export.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../../../core/widgets/lingo_desk_icon.dart';
import '../../../app_management/domain/entities/app.dart';
import '../../domain/entities/cloud_app.dart';

/// One app in the workspace listing.
///
/// The same tile serves both halves of the page: an app that also lives
/// here gets pull-and-remove, one that only exists in the cloud gets a
/// "pull to this machine".
class CloudAppTile extends StatelessWidget {
  const CloudAppTile({
    super.key,
    required this.cloudApp,
    required this.localApp,
    required this.isBusy,
    required this.onPull,
    required this.onDelete,
  });

  final CloudApp cloudApp;

  /// The local copy, or null when this app is cloud-only.
  final App? localApp;

  final bool isBusy;
  final VoidCallback? onPull;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);
    final hasLocal = localApp != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.border),
      ),
      child: Row(
        children: [
          AppAvatar(
            name: cloudApp.name,
            initials: appInitialsFor(cloudApp.name),
            iconImage: cloudApp.iconImage,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cloudApp.name,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: tokens.foreground,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${LocaleKeys.cloudKeyCount.tr(namedArgs: {'count': '${cloudApp.keyCount}'})}'
                  '  ·  '
                  '${LocaleKeys.cloudPushedAt.tr(namedArgs: {'time': DateFormatter.relative(cloudApp.pushedAt)})}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.muted,
                  ),
                ),
              ],
            ),
          ),
          if (isBusy)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else ...[
            TextButton(
              onPressed: onPull,
              child: Text(
                hasLocal
                    ? LocaleKeys.cloudPull.tr()
                    : LocaleKeys.cloudPullNew.tr(),
              ),
            ),
            IconButton(
              onPressed: onDelete,
              tooltip: LocaleKeys.cloudDelete.tr(),
              icon: LingoDeskIcon(
                HugeIcons.strokeRoundedDelete02,
                size: 18,
                color: tokens.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
