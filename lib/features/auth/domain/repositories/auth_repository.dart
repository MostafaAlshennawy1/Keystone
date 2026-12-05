import '../../../../core/errors/failures.dart';

/// Domain contract for authentication operations.
///
/// Results are expressed as Dart 3 records so callers can destructure the
/// outcome without depending on functional packages such as `dartz`.
abstract interface class AuthRepository {
  /// Authenticates with the remote API and persists the session locally.
  ///
  /// Returns `(failure: null, email: email)` on success, otherwise a
  /// non-null [Failure] and a `null` email.
  Future<({Failure? failure, String? email})> login({
    required String email,
    required String password,
  });

  /// Returns the email of the persisted session, or `email: null` when no
  /// valid session (access token) exists.
  Future<({Failure? failure, String? email})> getAuthenticatedUserEmail();

  /// Clears all persisted session data. Returns `null` on success.
  Future<Failure?> logout();
}
