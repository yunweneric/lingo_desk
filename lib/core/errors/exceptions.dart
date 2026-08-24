/// Exception thrown by data sources when local storage operations fail.
///
/// Repository implementations catch this and convert it to a [CacheFailure].
class CacheException implements Exception {
  const CacheException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Exception thrown by data sources when file operations fail.
class FileException implements Exception {
  const FileException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Exception thrown by AI provider clients when a translation request or a
/// credential check fails.
///
/// Repository implementations catch this and convert it to an [AiFailure].
class AiException implements Exception {
  const AiException(this.message, {this.statusCode});

  final String message;

  /// HTTP status returned by the provider, or null for transport failures.
  final int? statusCode;

  /// Whether retrying the same request could plausibly succeed.
  bool get isRetryable =>
      statusCode == null || statusCode == 429 || statusCode! >= 500;

  @override
  String toString() => message;
}

/// Exception thrown by the auth data source when a Firebase call fails.
///
/// Repository implementations catch this and convert it to an
/// [AuthFailure], mapping the provider's error code to a message the user
/// can act on.
class AuthException implements Exception {
  const AuthException(this.message, {this.isCancellation = false});

  final String message;

  /// Whether the user dismissed the flow rather than hitting an error.
  final bool isCancellation;

  @override
  String toString() => message;
}

/// Exception thrown by the cloud data source when a Firestore read or
/// write fails.
class CloudException implements Exception {
  const CloudException(this.message);

  final String message;

  @override
  String toString() => message;
}
