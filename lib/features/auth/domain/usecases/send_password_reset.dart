import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/localization/export.dart';
import '../../../../core/usecases/usecase.dart';
import '../repositories/auth_repository.dart';
import 'sign_in_with_email.dart';

/// Emails a password reset link.
class SendPasswordReset implements UseCase<void, String> {
  SendPasswordReset(this.repository);

  final AuthRepository repository;

  @override
  Future<Either<Failure, void>> call(String email) {
    final trimmed = email.trim();
    if (trimmed.isEmpty) {
      return Future.value(
        Left(AuthFailure(message: LocaleKeys.errorsAuthEmailRequired.tr())),
      );
    }
    if (!isProbablyEmail(trimmed)) {
      return Future.value(
        Left(AuthFailure(message: LocaleKeys.errorsAuthInvalidEmail.tr())),
      );
    }
    return repository.sendPasswordReset(trimmed);
  }
}
