/// Abstraction for reading and persisting authentication tokens.
///
/// Keeping this interface in `core/network/` prevents `AuthInterceptor` from
/// depending directly on `features/auth/`, preserving strict acyclic layering.
abstract interface class TokenStorage {
  Future<String?> getAccessToken();

  Future<String?> getRefreshToken();

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  });

  Future<void> clearTokens();
}
