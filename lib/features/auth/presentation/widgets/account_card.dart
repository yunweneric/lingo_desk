import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/localization/export.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../../../core/widgets/lingo_desk_icon.dart';
import '../../../../core/widgets/workspace_scaffold.dart';
import '../../domain/entities/auth_user.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';

/// Who is signed in, and the way out.
class AccountCard extends StatelessWidget {
  const AccountCard({super.key, required this.user, required this.isBusy});

  final AuthUser user;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);

    return WorkspaceSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppAvatar(
                name: user.label,
                initials: user.initials,
                iconImage: null,
                size: 44,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: tokens.foreground,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user.email,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: tokens.muted,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: isBusy
                    ? null
                    : () =>
                          context.read<AuthBloc>().add(SignOutRequestedEvent()),
                icon: const LingoDeskIcon(
                  HugeIcons.strokeRoundedLogout03,
                  size: 16,
                ),
                label: Text(LocaleKeys.authSignOut.tr()),
              ),
            ],
          ),
          if (!user.isEmailVerified) ...[
            const SizedBox(height: 12),
            _Hint(text: LocaleKeys.authVerifyEmail.tr()),
          ],
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final style = LingoDeskStatusStyle.of(context, LingoDeskStatus.warning);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: style.fill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: style.border),
      ),
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: style.foreground),
      ),
    );
  }
}
