import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/usecases/usecase.dart';
import '../entities/auth_user.dart';
import '../repositories/auth_repository.dart';

class EmailSignInParams {
  const EmailSignInParams({required this.email, required this.password});

  final String email;
  final String password;
}

/// Signs in with an email address and password.
class SignInWithEmail implements UseCase<AuthUser, EmailSignInParams> {
  SignInWithEmail(this.repository);

  final AuthRepository repository;

  @override
  Future<Either<Failure, AuthUser>> call(EmailSignInParams params) {
    final invalid = validateCredentials(params.email, params.password);
    if (invalid != null) {
      return Future.value(Left(invalid));
    }
    return repository.signInWithEmail(
      email: params.email.trim(),
      password: params.password,
    );
  }
}

/// Shared field checks, so the sign-in and sign-up forms reject the same
/// input for the same reasons before a request is ever sent.
Failure? validateCredentials(String email, String password) {
  if (email.trim().isEmpty) {
    return AuthFailure(message: LocaleKeys.errorsAuthEmailRequired.tr());
  }
  if (!isProbablyEmail(email.trim())) {
    return AuthFailure(message: LocaleKeys.errorsAuthInvalidEmail.tr());
  }
  if (password.isEmpty) {
    return AuthFailure(message: LocaleKeys.errorsAuthPasswordRequired.tr());
  }
  return null;
}

/// A deliberately loose check: something, an `@`, something, a dot,
/// something.
///
/// The authority on whether an address exists is the provider, not a
/// regex — this only catches the obvious typo before a round trip.
bool isProbablyEmail(String value) =>
    RegExp(r'^[^@\s]+@[^@\s.]+\.[^@\s]+$').hasMatch(value);
