/// Low-level exceptions thrown inside the Data Layer (DataSources / Network).
///
/// Repositories catch these exceptions and convert them into domain-friendly
/// [Failure] objects so the Presentation Layer never depends on HTTP or SQLite details.
class ServerException implements Exception {
  const ServerException({
    required this.message,
    this.statusCode,
  });

  final String message;
  final int? statusCode;

  @override
  String toString() =>
      'ServerException(statusCode: $statusCode, message: $message)';
}

/// Thrown when an authentication token is invalid or cannot be refreshed.
class UnauthorizedException extends ServerException {
  const UnauthorizedException({
    super.message = 'Session expired. Please sign in again.',
    super.statusCode = 401,
  });
}

/// Thrown when local persistence (SQLite or Secure Storage) fails.
class CacheException implements Exception {
  const CacheException({required this.message});

  final String message;

  @override
  String toString() => 'CacheException(message: $message)';
}
