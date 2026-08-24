import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../entities/auth_user.dart';

/// Account operations, all optional to the running of the app.
///
/// Every method can fail with an [AuthFailure]; a user who dismissed a
/// sign-in sheet comes back as one with `isCancellation` set, so the UI can
/// stay quiet instead of raising an error.
abstract class AuthRepository {
  /// The account currently signed in, or null.
  AuthUser? get currentUser;

  /// Emits on every sign-in and sign-out.
  Stream<AuthUser?> authStateChanges();

  /// A valid Firebase id token for authorising a Firestore call, refreshed
  /// if it is close to expiring. Null when nobody is signed in.
  ///
  /// The cloud layer needs this because it speaks to Firestore over REST,
  /// where every request carries the token itself rather than a plugin
  /// doing it invisibly.
  Future<String?> idToken();

  /// Restores a persisted session, if there is one. Awaited during DI so
  /// the first frame already knows who is signed in.
  Future<void> restore();

  Future<Either<Failure, AuthUser>> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  });

  Future<Either<Failure, AuthUser>> signInWithEmail({
    required String email,
    required String password,
  });

  /// Runs whichever Google flow this platform supports, then exchanges the
  /// resulting identity token with Firebase.
  Future<Either<Failure, AuthUser>> signInWithGoogle();

  Future<Either<Failure, void>> sendPasswordReset(String email);

  Future<Either<Failure, void>> signOut();
}
