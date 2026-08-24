import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../entities/auth_user.dart';
import '../repositories/auth_repository.dart';

/// Signs in through Google.
///
/// Which flow runs is a platform detail the repository owns: the plugin
/// where one exists, a loopback OAuth exchange on Windows.
class SignInWithGoogle implements UseCase<AuthUser, NoParams> {
  SignInWithGoogle(this.repository);

  final AuthRepository repository;

  @override
  Future<Either<Failure, AuthUser>> call(NoParams params) =>
      repository.signInWithGoogle();
}
