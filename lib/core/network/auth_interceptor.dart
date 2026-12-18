import 'package:dio/dio.dart';

import '../constants/api_constants.dart';
import 'token_storage.dart';

/// Attaches the Bearer access token to outgoing requests and transparently
/// refreshes expired tokens on HTTP 401 responses.
///
/// Extending [QueuedInterceptor] ensures that if multiple requests fail with 401
/// concurrently, Dio queues them sequentially so only ONE token refresh runs.
class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({
    required TokenStorage tokenStorage,
    required Dio refreshDio,
    void Function()? onSessionExpired,
  })  : _tokenStorage = tokenStorage,
        _refreshDio = refreshDio,
        _onSessionExpired = onSessionExpired;

  static const String _retriedKey = '_auth_retried';

  final TokenStorage _tokenStorage;

  /// Separate unauthenticated Dio instance used for token refresh and retries
  /// so refreshing a token never re-enters this interceptor and deadlocks.
  final Dio _refreshDio;

  final void Function()? _onSessionExpired;

  bool _isAuthPath(String path) => path.startsWith('/auth/');

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (ApiConstants.useSupabase && options.headers['apikey'] == null) {
      options.headers['apikey'] = ApiConstants.supabaseAnonKey;
    }

    if (!_isAuthPath(options.path)) {
      final accessToken = await _tokenStorage.getAccessToken();
      if (accessToken != null && accessToken.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $accessToken';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final statusCode = err.response?.statusCode;
    final alreadyRetried = err.requestOptions.extra[_retriedKey] == true;

    if (statusCode != 401 ||
        alreadyRetried ||
        _isAuthPath(err.requestOptions.path)) {
      handler.next(err);
      return;
    }

    // If an earlier queued 401 already refreshed the token, retry directly
    // instead of issuing a duplicate refresh request.
    final currentAccessToken = await _tokenStorage.getAccessToken();
    final failedAuthHeader =
        err.requestOptions.headers['Authorization'] as String?;
    if (currentAccessToken != null &&
        currentAccessToken.isNotEmpty &&
        failedAuthHeader != 'Bearer $currentAccessToken') {
      try {
        final retryResponse =
            await _retryRequest(err.requestOptions, currentAccessToken);
        handler.resolve(retryResponse);
      } on DioException catch (retryErr) {
        handler.next(retryErr);
      } catch (_) {
        handler.next(err);
      }
      return;
    }

    final refreshToken = await _tokenStorage.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      await _handleSessionExpired();
      handler.next(err);
      return;
    }

    try {
      final endpoint = ApiConstants.useSupabase
          ? ApiConstants.supabaseRefreshEndpoint
          : ApiConstants.refreshTokenEndpoint;

      final refreshResponse = await _refreshDio.post<Map<String, dynamic>>(
        endpoint,
        data: {'refresh_token': refreshToken},
      );

      final data = refreshResponse.data;
      final newAccessToken = data?['access_token'] as String?;
      final newRefreshToken =
          (data?['refresh_token'] as String?) ?? refreshToken;

      if (newAccessToken == null || newAccessToken.isEmpty) {
        await _handleSessionExpired();
        handler.next(err);
        return;
      }

      await _tokenStorage.saveTokens(
        accessToken: newAccessToken,
        refreshToken: newRefreshToken,
      );

      final retryResponse =
          await _retryRequest(err.requestOptions, newAccessToken);
      handler.resolve(retryResponse);
    } on DioException {
      await _handleSessionExpired();
      handler.next(err);
    } catch (_) {
      await _handleSessionExpired();
      handler.next(err);
    }
  }

  Future<Response<dynamic>> _retryRequest(
    RequestOptions requestOptions,
    String accessToken,
  ) {
    requestOptions.headers['Authorization'] = 'Bearer $accessToken';
    requestOptions.extra[_retriedKey] = true;
    return _refreshDio.fetch<dynamic>(requestOptions);
  }

  Future<void> _handleSessionExpired() async {
    await _tokenStorage.clearTokens();
    _onSessionExpired?.call();
  }
}
