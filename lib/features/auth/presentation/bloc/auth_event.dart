abstract class AuthEvent {}

/// Switches the form between signing in and creating an account.
class AuthModeToggledEvent extends AuthEvent {
  AuthModeToggledEvent({required this.isSignUp});

  final bool isSignUp;
}

class EmailSubmittedEvent extends AuthEvent {
  EmailSubmittedEvent({
    required this.email,
    required this.password,
    this.displayName,
  });

  final String email;
  final String password;
  final String? displayName;
}

class GoogleSignInRequestedEvent extends AuthEvent {}

class PasswordResetRequestedEvent extends AuthEvent {
  PasswordResetRequestedEvent(this.email);

  final String email;
}

class SignOutRequestedEvent extends AuthEvent {}
