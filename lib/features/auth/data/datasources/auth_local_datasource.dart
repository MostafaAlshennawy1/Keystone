import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/errors/exceptions.dart';
import '../../../../core/network/token_storage.dart';

/// Secure, on-device persistence for auth tokens and the signed-in email.
///
/// Implements [TokenStorage] so the same instance can be injected into
/// `AuthInterceptor` (core layer) without core depending on this feature.
/// All storage errors are wrapped in [CacheException].
class AuthLocalDataSource implements TokenStorage {
  AuthLocalDataSource({FlutterSecureStorage? secureStorage})
      : _storage = secureStorage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> getAccessToken() =>
      _guard(() => _storage.read(key: ApiConstants.accessTokenKey));

  @override
  Future<String?> getRefreshToken() =>
      _guard(() => _storage.read(key: ApiConstants.refreshTokenKey));

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) =>
      _guard(() async {
        await _storage.write(
          key: ApiConstants.accessTokenKey,
          value: accessToken,
        );
        await _storage.write(
          key: ApiConstants.refreshTokenKey,
          value: refreshToken,
        );
      });

  @override
  Future<void> clearTokens() => _guard(() async {
        await _storage.delete(key: ApiConstants.accessTokenKey);
        await _storage.delete(key: ApiConstants.refreshTokenKey);
      });

  Future<void> saveUserEmail(String email) => _guard(
        () => _storage.write(key: ApiConstants.userEmailKey, value: email),
      );

  Future<String?> getUserEmail() =>
      _guard(() => _storage.read(key: ApiConstants.userEmailKey));

  /// Removes access token, refresh token, and the stored email.
  Future<void> clearAll() => _guard(() async {
        await clearTokens();
        await _storage.delete(key: ApiConstants.userEmailKey);
      });

  /// Runs [action] and converts any storage error into [CacheException].
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on CacheException {
      rethrow;
    } catch (e) {
      throw CacheException(message: 'Secure storage error: $e');
    }
  }
}
