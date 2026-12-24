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

  /// Registers a new user with the remote API and persists the session locally
  /// if a session token is issued immediately.
  Future<({Failure? failure, String? email, bool needsEmailConfirmation})>
  signUp({required String email, required String password});

  /// Resends the signup confirmation email (with the app deep link as the
  /// redirect target) for [email].
  Future<Failure?> resendConfirmationEmail(String email);

  /// Persists a session delivered via the email-verification deep link
  /// (`keystone://auth/callback#access_token=…&refresh_token=…`) and
  /// returns the signed-in user's email.
  Future<({Failure? failure, String? email})> completeEmailConfirmation({
    required String accessToken,
    required String refreshToken,
  });

  /// Returns the email of the persisted session, or `email: null` when no
  /// valid session (access token) exists.
  Future<({Failure? failure, String? email})> getAuthenticatedUserEmail();

  /// Sends a password reset email for [email]. Returns `null` on success.
  Future<Failure?> requestPasswordReset(String email);

  /// Deletes the current user's account and clears local data.
  /// Returns `null` on success.
  Future<Failure?> deleteAccount();

  /// Clears all persisted session data. Returns `null` on success.
  Future<Failure?> logout();
}
