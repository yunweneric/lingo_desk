/// Base class for all failures returned by repositories and use cases.
///
/// Failures travel through the domain layer inside `Either<Failure, T>`
/// (from the `dartz` package) instead of thrown exceptions.
abstract class Failure {
  const Failure({required this.message});

  final String message;
}

/// Failure raised when reading from or writing to local storage fails.
class CacheFailure extends Failure {
  const CacheFailure({required super.message});
}

/// Failure raised when user input or imported data is invalid.
class ValidationFailure extends Failure {
  const ValidationFailure({required super.message});
}

/// Failure raised when picking, reading, or writing files fails.
class FileFailure extends Failure {
  const FileFailure({required super.message});
}

/// Failure raised when an AI provider request fails.
class AiFailure extends Failure {
  const AiFailure({required super.message});
}

/// Failure raised when signing in, signing up or refreshing a session
/// fails.
class AuthFailure extends Failure {
  const AuthFailure({required super.message, this.isCancellation = false});

  /// True when the user simply dismissed a sign-in sheet.
  ///
  /// Not really a failure, but it arrives on the same path, and the UI
  /// needs to tell the two apart: a cancelled sign-in should leave the
  /// screen quiet rather than raising a red toast.
  final bool isCancellation;
}

/// Failure raised when a cloud read or write does not complete.
class CloudFailure extends Failure {
  const CloudFailure({required super.message});
}
