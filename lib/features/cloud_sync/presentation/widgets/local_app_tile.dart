import 'package:flutter/material.dart';

import '../../../../core/localization/export.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../../app_management/domain/entities/app.dart';

/// A local app with the button that would send it to the workspace.
///
/// Separate from [CloudAppTile] because the two show different facts: this
/// one has no push time and no key count from the server, and its only
/// action is the upload.
class LocalAppTile extends StatelessWidget {
  const LocalAppTile({
    super.key,
    required this.app,
    required this.isBusy,
    required this.isPushed,
    required this.onPush,
  });

  final App app;
  final bool isBusy;

  /// Whether a copy already exists in the workspace, which turns the
  /// action from "push" into "push again".
  final bool isPushed;

  final VoidCallback? onPush;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);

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
            name: app.name,
            initials: app.initials,
            iconImage: app.iconImage,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  app.name,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: tokens.foreground,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  app.allLanguages.join(', '),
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
          else
            FilledButton(
              onPressed: onPush,
              child: Text(
                isPushed
                    ? LocaleKeys.cloudRepush.tr()
                    : LocaleKeys.cloudPush.tr(),
              ),
            ),
        ],
      ),
    );
  }
}
