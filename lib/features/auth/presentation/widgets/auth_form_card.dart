import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/localization/export.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../../core/widgets/lingo_desk_field.dart';
import '../../../../core/widgets/lingo_desk_icon.dart';
import '../../../../core/widgets/lingo_desk_text_field.dart';
import '../../../../core/widgets/workspace_scaffold.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';

/// Sign in or create an account.
///
/// One card for both, because they differ by a single field and a label —
/// two screens would be two things to keep in step for no gain.
class AuthFormCard extends StatefulWidget {
  const AuthFormCard({
    super.key,
    required this.state,
    required this.canUseGoogle,
  });

  final AuthFormState state;

  /// Whether this platform has a working Google flow. False hides the
  /// button rather than showing one that cannot work.
  final bool canUseGoogle;

  @override
  State<AuthFormCard> createState() => _AuthFormCardState();
}

class _AuthFormCardState extends State<AuthFormCard> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _displayName = TextEditingController();
  bool _showPassword = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _displayName.dispose();
    super.dispose();
  }

  void _submit() {
    context.read<AuthBloc>().add(
      EmailSubmittedEvent(
        email: _email.text,
        password: _password.text,
        displayName: widget.state.isSignUp ? _displayName.text : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);
    final state = widget.state;
    final bloc = context.read<AuthBloc>();

    return WorkspaceSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            state.isSignUp
                ? LocaleKeys.authSignUp.tr()
                : LocaleKeys.authSignIn.tr(),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: tokens.foreground,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            LocaleKeys.authSignedOutBody.tr(),
            style: theme.textTheme.bodySmall?.copyWith(color: tokens.muted),
          ),
          const SizedBox(height: 16),
          if (state.isSignUp) ...[
            LingoDeskTextField(
              key: const ValueKey('auth-display-name'),
              controller: _displayName,
              label: LocaleKeys.authDisplayName.tr(),
              hintText: LocaleKeys.authDisplayNameHint.tr(),
              size: LingoDeskFieldSize.large,
              enabled: !state.isBusy,
              prefixIcon: HugeIcons.strokeRoundedUserCircle,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
          ],
          LingoDeskTextField(
            key: const ValueKey('auth-email'),
            controller: _email,
            label: LocaleKeys.authEmail.tr(),
            hintText: LocaleKeys.authEmailHint.tr(),
            size: LingoDeskFieldSize.large,
            enabled: !state.isBusy,
            isRequired: true,
            prefixIcon: HugeIcons.strokeRoundedMail01,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          LingoDeskTextField(
            key: const ValueKey('auth-password'),
            controller: _password,
            label: LocaleKeys.authPassword.tr(),
            hintText: state.isSignUp ? LocaleKeys.authPasswordHint.tr() : null,
            size: LingoDeskFieldSize.large,
            enabled: !state.isBusy,
            isRequired: true,
            obscureText: !_showPassword,
            prefixIcon: HugeIcons.strokeRoundedLockPassword,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            suffix: IconButton(
              onPressed: () => setState(() => _showPassword = !_showPassword),
              icon: LingoDeskIcon(
                _showPassword
                    ? HugeIcons.strokeRoundedViewOff
                    : HugeIcons.strokeRoundedView,
                size: 18,
                color: tokens.muted,
              ),
            ),
          ),
          if (state.errorMessage case final error?) ...[
            const SizedBox(height: 10),
            _Message(text: error, status: LingoDeskStatus.error),
          ],
          if (state.infoMessage case final info?) ...[
            const SizedBox(height: 10),
            _Message(text: info, status: LingoDeskStatus.success),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: state.isBusy ? null : _submit,
              child: Text(
                state.isSignUp
                    ? LocaleKeys.authSignUp.tr()
                    : LocaleKeys.authSignIn.tr(),
              ),
            ),
          ),
          if (widget.canUseGoogle) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: Divider(color: tokens.border)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    LocaleKeys.authOr.tr(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tokens.muted,
                    ),
                  ),
                ),
                Expanded(child: Divider(color: tokens.border)),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: state.isBusy
                    ? null
                    : () => bloc.add(GoogleSignInRequestedEvent()),
                icon: const LingoDeskIcon(
                  HugeIcons.strokeRoundedGoogle,
                  size: 18,
                ),
                label: Text(LocaleKeys.authContinueWithGoogle.tr()),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: state.isBusy
                    ? null
                    : () => bloc.add(
                        AuthModeToggledEvent(isSignUp: !state.isSignUp),
                      ),
                child: Text(
                  state.isSignUp
                      ? LocaleKeys.authHaveAccount.tr()
                      : LocaleKeys.authNeedAccount.tr(),
                ),
              ),
              if (!state.isSignUp)
                TextButton(
                  onPressed: state.isBusy
                      ? null
                      : () =>
                            bloc.add(PasswordResetRequestedEvent(_email.text)),
                  child: Text(LocaleKeys.authForgotPassword.tr()),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.status});

  final String text;
  final LingoDeskStatus status;

  @override
  Widget build(BuildContext context) {
    final style = LingoDeskStatusStyle.of(context, status);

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
