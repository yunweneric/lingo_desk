import 'package:dartz/dartz.dart';

import '../../../../core/errors/exceptions.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/localization/export.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_remote_data_source.dart';

class AuthRepositoryImpl implements AuthRepository {
  const AuthRepositoryImpl({required this.remoteDataSource});

  final AuthRemoteDataSource remoteDataSource;

  @override
  AuthUser? get currentUser => remoteDataSource.currentUser;

  @override
  Stream<AuthUser?> authStateChanges() => remoteDataSource.authStateChanges();

  @override
  Future<String?> idToken() => remoteDataSource.idToken();

  @override
  Future<void> restore() => remoteDataSource.restore();

  @override
  Future<Either<Failure, AuthUser>> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) {
    return _guard(
      () => remoteDataSource.signUpWithEmail(
        email: email,
        password: password,
        displayName: displayName,
      ),
    );
  }

  @override
  Future<Either<Failure, AuthUser>> signInWithEmail({
    required String email,
    required String password,
  }) {
    return _guard(
      () => remoteDataSource.signInWithEmail(email: email, password: password),
    );
  }

  @override
  Future<Either<Failure, AuthUser>> signInWithGoogle() async {
    try {
      final user = await remoteDataSource.signInWithGoogle();
      if (user == null) {
        // Dismissing the consent screen is a decision, not a fault. It is
        // flagged so the UI can fall silent rather than show a red toast.
        return Left(
          AuthFailure(
            message: LocaleKeys.errorsAuthGoogleFailed.tr(
              namedArgs: {'error': 'canceled'},
            ),
            isCancellation: true,
          ),
        );
      }
      return Right(user);
    } on AuthException catch (e) {
      return Left(
        AuthFailure(message: e.message, isCancellation: e.isCancellation),
      );
    } on Exception catch (e) {
      return Left(AuthFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> sendPasswordReset(String email) =>
      _guard(() => remoteDataSource.sendPasswordReset(email));

  @override
  Future<Either<Failure, void>> signOut() => _guard(remoteDataSource.signOut);

  Future<Either<Failure, T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Right(await action());
    } on AuthException catch (e) {
      return Left(
        AuthFailure(message: e.message, isCancellation: e.isCancellation),
      );
    } on Exception catch (e) {
      return Left(AuthFailure(message: e.toString()));
    }
  }
}
