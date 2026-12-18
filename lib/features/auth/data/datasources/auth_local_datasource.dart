import 'package:flutter/services.dart';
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

  // In-memory mirrors of secure-storage values. The access token is read on
  // every outgoing request (AuthInterceptor) and the user id on every
  // Supabase push; caching avoids a platform-channel/Keystore round-trip
  // per call in those hot paths. Flags distinguish "not read yet" from a
  // cached null.
  String? _accessToken;
  bool _hasAccessToken = false;
  String? _refreshToken;
  bool _hasRefreshToken = false;
  String? _userEmail;
  bool _hasUserEmail = false;
  String? _userId;
  bool _hasUserId = false;

  @override
  Future<String?> getAccessToken() async {
    if (_hasAccessToken) return _accessToken;
    final value = await _readKeySafely(ApiConstants.accessTokenKey);
    // clearAll (via PlatformException recovery) may have populated the
    // cache meanwhile; don't overwrite a fresher value.
    if (!_hasAccessToken) {
      _accessToken = value;
      _hasAccessToken = true;
    }
    return _accessToken;
  }

  @override
  Future<String?> getRefreshToken() async {
    if (_hasRefreshToken) return _refreshToken;
    final value = await _readKeySafely(ApiConstants.refreshTokenKey);
    if (!_hasRefreshToken) {
      _refreshToken = value;
      _hasRefreshToken = true;
    }
    return _refreshToken;
  }

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) => _guard(() async {
    await _storage.write(key: ApiConstants.accessTokenKey, value: accessToken);
    await _storage.write(
      key: ApiConstants.refreshTokenKey,
      value: refreshToken,
    );
    _accessToken = accessToken;
    _hasAccessToken = true;
    _refreshToken = refreshToken;
    _hasRefreshToken = true;
  });

  void _resetTokenCache() {
    _accessToken = null;
    _hasAccessToken = false;
    _refreshToken = null;
    _hasRefreshToken = false;
  }

  @override
  Future<void> clearTokens() => _guard(() async {
    _resetTokenCache();
    await _storage.delete(key: ApiConstants.accessTokenKey);
    await _storage.delete(key: ApiConstants.refreshTokenKey);
  });

  Future<void> saveUserEmail(String email) => _guard(() async {
    await _storage.write(key: ApiConstants.userEmailKey, value: email);
    _userEmail = email;
    _hasUserEmail = true;
  });

  Future<String?> getUserEmail() async {
    if (_hasUserEmail) return _userEmail;
    final value = await _readKeySafely(ApiConstants.userEmailKey);
    if (!_hasUserEmail) {
      _userEmail = value;
      _hasUserEmail = true;
    }
    return _userEmail;
  }

  Future<void> saveUserId(String userId) => _guard(() async {
    await _storage.write(key: ApiConstants.userIdKey, value: userId);
    _userId = userId;
    _hasUserId = true;
  });

  Future<String?> getUserId() async {
    if (_hasUserId) return _userId;
    final value = await _readKeySafely(ApiConstants.userIdKey);
    if (!_hasUserId) {
      _userId = value;
      _hasUserId = true;
    }
    return _userId;
  }

  Future<String?> _readKeySafely(String key) => _guard(() async {
    try {
      return await _storage.read(key: key);
    } on PlatformException {
      try {
        await clearAll();
      } catch (_) {}
      return null;
    }
  });

  /// Removes access token, refresh token, stored email, and user ID.
  Future<void> clearAll() => _guard(() async {
    _userEmail = null;
    _hasUserEmail = false;
    _userId = null;
    _hasUserId = false;
    await clearTokens();
    await _storage.delete(key: ApiConstants.userEmailKey);
    await _storage.delete(key: ApiConstants.userIdKey);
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
