import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/firebase/cloud_availability.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/preferences/auth_controller.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../../core/widgets/lingo_desk_toast.dart';
import '../../../../core/widgets/workspace_scaffold.dart';
import '../../../settings/presentation/pages/settings_pane.dart';
import '../../data/datasources/google_auth_delegate.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_state.dart';
import '../widgets/account_card.dart';
import '../widgets/auth_form_card.dart';

/// The account pane: sign in, or see who is signed in.
///
/// Reached from the sidebar, never forced. There is no auth redirect in the
/// router by design — LingoDesk works completely without an account, and an
/// account only unlocks pushing an app to your own cloud workspace.
class SettingsAccountPage extends StatelessWidget {
  const SettingsAccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = getIt<AuthController>();

    return SettingsPane(
      title: LocaleKeys.authTitle.tr(),
      listenable: auth,
      builder: (context) => BlocProvider(
        create: (_) => getIt<AuthBloc>(),
        child: _AccountView(auth: auth),
      ),
    );
  }
}

class _AccountView extends StatelessWidget {
  const _AccountView({required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    if (!CloudAvailability.isEnabled) {
      return const _UnavailableCard();
    }

    return BlocConsumer<AuthBloc, AuthFormState>(
      listener: (context, state) {
        if (state.user case final user?) {
          context.showSuccessToast(
            LocaleKeys.authWelcomeToast.tr(namedArgs: {'email': user.email}),
          );
        }
      },
      builder: (context, state) {
        final user = auth.user;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (user != null)
              AccountCard(user: user, isBusy: state.isBusy)
            else
              // The delegate is the authority on whether Google can work
              // here: the loopback flow needs a local socket and a client
              // id, so it is available everywhere except the web and
              // wherever no client id was supplied. Asking it keeps the
              // button off screens where pressing it could only fail.
              AuthFormCard(
                state: state,
                canUseGoogle: getIt<GoogleAuthDelegate>().isAvailable,
              ),
          ],
        );
      },
    );
  }
}

/// Shown where accounts cannot work: Linux, or a build with no Firebase
/// project configured.
class _UnavailableCard extends StatelessWidget {
  const _UnavailableCard();

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);
    final theme = Theme.of(context);

    return WorkspaceSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            LocaleKeys.authUnavailableTitle.tr(),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: tokens.foreground,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            LocaleKeys.authUnavailableBody.tr(),
            style: theme.textTheme.bodySmall?.copyWith(color: tokens.muted),
          ),
        ],
      ),
    );
  }
}
