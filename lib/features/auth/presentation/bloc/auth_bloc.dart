import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/usecases/usecase.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/usecases/send_password_reset.dart';
import '../../domain/usecases/sign_in_with_email.dart';
import '../../domain/usecases/sign_in_with_google.dart';
import '../../domain/usecases/sign_out.dart';
import '../../domain/usecases/sign_up_with_email.dart';
import 'auth_event.dart';
import 'auth_state.dart';

/// Drives the account form.
class AuthBloc extends Bloc<AuthEvent, AuthFormState> {
  AuthBloc({
    required this.signInWithEmail,
    required this.signUpWithEmail,
    required this.signInWithGoogle,
    required this.sendPasswordReset,
    required this.signOut,
  }) : super(const AuthFormState()) {
    on<AuthModeToggledEvent>(_onModeToggled);
    on<EmailSubmittedEvent>(_onEmailSubmitted);
    on<GoogleSignInRequestedEvent>(_onGoogleSignIn);
    on<PasswordResetRequestedEvent>(_onPasswordReset);
    on<SignOutRequestedEvent>(_onSignOut);
  }

  final SignInWithEmail signInWithEmail;
  final SignUpWithEmail signUpWithEmail;
  final SignInWithGoogle signInWithGoogle;
  final SendPasswordReset sendPasswordReset;
  final SignOut signOut;

  void _onModeToggled(AuthModeToggledEvent event, Emitter<AuthFormState> emit) {
    emit(state.copyWith(isSignUp: event.isSignUp, clearMessages: true));
  }

  Future<void> _onEmailSubmitted(
    EmailSubmittedEvent event,
    Emitter<AuthFormState> emit,
  ) async {
    if (state.isBusy) {
      return;
    }
    emit(state.copyWith(isBusy: true, clearMessages: true));

    final result = state.isSignUp
        ? await signUpWithEmail(
            EmailSignUpParams(
              email: event.email,
              password: event.password,
              displayName: event.displayName,
            ),
          )
        : await signInWithEmail(
            EmailSignInParams(email: event.email, password: event.password),
          );

    _emitResult(result, emit);
  }

  Future<void> _onGoogleSignIn(
    GoogleSignInRequestedEvent event,
    Emitter<AuthFormState> emit,
  ) async {
    if (state.isBusy) {
      return;
    }
    emit(state.copyWith(isBusy: true, clearMessages: true));
    _emitResult(await signInWithGoogle(const NoParams()), emit);
  }

  Future<void> _onPasswordReset(
    PasswordResetRequestedEvent event,
    Emitter<AuthFormState> emit,
  ) async {
    if (state.isBusy) {
      return;
    }
    emit(state.copyWith(isBusy: true, clearMessages: true));

    final result = await sendPasswordReset(event.email);
    emit(
      result.fold(
        (failure) =>
            state.copyWith(isBusy: false, errorMessage: failure.message),
        (_) => state.copyWith(
          isBusy: false,
          infoMessage: LocaleKeys.authResetSent.tr(
            namedArgs: {'email': event.email.trim()},
          ),
        ),
      ),
    );
  }

  Future<void> _onSignOut(
    SignOutRequestedEvent event,
    Emitter<AuthFormState> emit,
  ) async {
    emit(state.copyWith(isBusy: true, clearMessages: true));
    final result = await signOut(const NoParams());
    emit(
      result.fold(
        (failure) =>
            state.copyWith(isBusy: false, errorMessage: failure.message),
        (_) => const AuthFormState(),
      ),
    );
  }

  /// Shared tail for the three flows that end in a signed-in user.
  ///
  /// A cancelled Google sheet comes back as a failure but is not one, so
  /// it clears the busy flag and says nothing.
  void _emitResult(
    Either<Failure, AuthUser> result,
    Emitter<AuthFormState> emit,
  ) {
    emit(
      result.fold(
        (failure) => state.copyWith(
          isBusy: false,
          errorMessage: failure is AuthFailure && failure.isCancellation
              ? null
              : failure.message,
        ),
        (user) => state.copyWith(isBusy: false, user: user),
      ),
    );
  }
}
