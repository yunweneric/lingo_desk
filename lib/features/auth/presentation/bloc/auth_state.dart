import '../../domain/entities/auth_user.dart';

/// The account form's state.
///
/// One state class rather than a hierarchy: the form is always on screen,
/// and signing in only flips flags on it.
class AuthFormState {
  const AuthFormState({
    this.isSignUp = false,
    this.isBusy = false,
    this.errorMessage,
    this.infoMessage,
    this.user,
  });

  final bool isSignUp;

  /// True while a request is in flight, so the buttons lock together.
  final bool isBusy;

  final String? errorMessage;

  /// Non-error feedback, e.g. confirmation that a reset email went out.
  final String? infoMessage;

  /// Set on the state that completes a sign-in, so the page can toast and
  /// clear its fields once.
  final AuthUser? user;

  AuthFormState copyWith({
    bool? isSignUp,
    bool? isBusy,
    String? errorMessage,
    String? infoMessage,
    AuthUser? user,
    bool clearMessages = false,
    bool clearUser = true,
  }) {
    return AuthFormState(
      isSignUp: isSignUp ?? this.isSignUp,
      isBusy: isBusy ?? this.isBusy,
      errorMessage: clearMessages ? null : (errorMessage ?? this.errorMessage),
      infoMessage: clearMessages ? null : (infoMessage ?? this.infoMessage),
      // The signed-in user is a one-shot signal, not standing state: the
      // page reacts to it once and the next emission drops it.
      user: clearUser ? user : (user ?? this.user),
    );
  }
}
