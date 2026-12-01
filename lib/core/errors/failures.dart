import 'package:equatable/equatable.dart';

/// Base failure type returned across Domain/Repository boundaries.
///
/// Extending [Equatable] gives value equality, which makes testing Cubit error
/// states with `bloc_test` clean and predictable.
abstract class Failure extends Equatable {
  const Failure({required this.message});

  final String message;

  @override
  List<Object?> get props => [message];
}

/// Represents a failure originating from a remote REST API call.
class ServerFailure extends Failure {
  const ServerFailure({
    required super.message,
    this.statusCode,
  });

  final int? statusCode;

  @override
  List<Object?> get props => [message, statusCode];
}

/// Represents a failure reading from or writing to local SQLite/Secure Storage.
class CacheFailure extends Failure {
  const CacheFailure({required super.message});
}

/// Represents an offline or unreachable network condition.
class NetworkFailure extends Failure {
  const NetworkFailure({
    super.message = 'No internet connection. Changes are saved locally.',
  });
}

/// Represents an authentication or session-expiry failure.
class AuthFailure extends Failure {
  const AuthFailure({required super.message});
}
