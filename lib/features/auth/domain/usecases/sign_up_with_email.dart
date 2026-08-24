import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/usecases/usecase.dart';
import '../entities/auth_user.dart';
import '../repositories/auth_repository.dart';
import 'sign_in_with_email.dart';

/// Shortest password Firebase will accept.
const int kMinPasswordLength = 6;

class EmailSignUpParams {
  const EmailSignUpParams({
    required this.email,
    required this.password,
    this.displayName,
  });

  final String email;
  final String password;
  final String? displayName;
}

/// Creates an account from an email address and password.
class SignUpWithEmail implements UseCase<AuthUser, EmailSignUpParams> {
  SignUpWithEmail(this.repository);

  final AuthRepository repository;

  @override
  Future<Either<Failure, AuthUser>> call(EmailSignUpParams params) {
    final invalid = validateCredentials(params.email, params.password);
    if (invalid != null) {
      return Future.value(Left(invalid));
    }
    // Checked here as well as by Firebase so the form can say so without
    // a round trip, and say it in the user's language.
    if (params.password.length < kMinPasswordLength) {
      return Future.value(
        Left(AuthFailure(message: LocaleKeys.errorsAuthWeakPassword.tr())),
      );
    }
    return repository.signUpWithEmail(
      email: params.email.trim(),
      password: params.password,
      displayName: params.displayName?.trim(),
    );
  }
}
