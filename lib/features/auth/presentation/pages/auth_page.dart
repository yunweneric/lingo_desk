import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/firebase/cloud_availability.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/responsive/breakpoints.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/lingo_desk_tokens.dart';
import '../../../../core/widgets/lingo_desk_icon.dart';
import '../../../../core/widgets/lingo_desk_mark.dart';
import '../../../../core/widgets/lingo_desk_toast.dart';
import '../../../../core/widgets/workspace_scaffold.dart';
import '../../data/datasources/google_auth_delegate.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_state.dart';
import '../widgets/auth_form_card.dart';

/// Sign in or create an account, on its own full-screen page.
///
/// Deliberately outside the app shell: signing in is a single focused task,
/// not a place you navigate around in, and the sidebar behind a login form
/// invites you to wander off mid-flow. It is still never *forced* — nothing
/// redirects here, and the whole app works signed out. You arrive from the
/// cloud workspace and you leave the moment you are done.
class AuthPage extends StatelessWidget {
  const AuthPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<AuthBloc>(),
      child: const _AuthView(),
    );
  }
}

class _AuthView extends StatelessWidget {
  const _AuthView();

  /// Leaves the page, falling back to the cloud workspace when there is no
  /// history to pop — a deep link straight to `/auth` has none.
  static void _leave(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.settingsCloud);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LingoDeskTokens.of(context);

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: BlocConsumer<AuthBloc, AuthFormState>(
          listenWhen: (previous, current) => current.user != null,
          listener: (context, state) {
            final user = state.user;
            if (user == null) {
              return;
            }
            context.showSuccessToast(
              LocaleKeys.authWelcomeToast.tr(namedArgs: {'email': user.email}),
            );
            // The job is done, so the page gets out of the way rather than
            // sitting there showing a form nobody needs any more.
            _leave(context);
          },
          builder: (context, state) => Stack(
            children: [
              Align(
                alignment: AlignmentDirectional.topStart,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: IconButton(
                    onPressed: state.isBusy ? null : () => _leave(context),
                    tooltip: LocaleKeys.commonClose.tr(),
                    icon: LingoDeskIcon(
                      HugeIcons.strokeRoundedArrowLeft02,
                      size: 20,
                      color: tokens.muted,
                    ),
                  ),
                ),
              ),
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 56, 24, 32),
                  child: ResponsiveBuilder(
                    builder: (context, size, _) => ConstrainedBox(
                      // A sign-in form has no business filling a 2000px
                      // desktop window; it stays a column you can read.
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const LingoDeskMark(size: 44, showWordmark: true),
                          const SizedBox(height: 24),
                          if (CloudAvailability.isEnabled)
                            AuthFormCard(
                              state: state,
                              // The delegate is the authority on whether
                              // Google can work here: the loopback flow
                              // needs a local socket and a client id, so
                              // it is unavailable on the web and wherever
                              // no client id was supplied. Asking it keeps
                              // the button off screens where pressing it
                              // could only fail.
                              canUseGoogle:
                                  getIt<GoogleAuthDelegate>().isAvailable,
                            )
                          else
                            const _UnavailableCard(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown where accounts cannot work: a build with no project configured.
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
