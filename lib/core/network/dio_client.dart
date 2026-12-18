import 'package:dio/dio.dart';

import '../constants/api_constants.dart';
import 'auth_interceptor.dart';
import 'mock_remote_interceptor.dart';
import 'token_storage.dart';

/// Configures and exposes the application's primary [Dio] HTTP client.
///
/// Also maintains a separate [_refreshDio] instance without [AuthInterceptor]
/// so token refresh requests never deadlock [QueuedInterceptor].
class DioClient {
  DioClient({
    required TokenStorage tokenStorage,
    bool? useMockRemote,
    MockRemoteInterceptor? mockRemoteInterceptor,
    String? mockStoragePath,
    Future<String?> Function()? mockStoragePathProvider,
    void Function()? onSessionExpired,
  }) : _mockRemoteInterceptor =
           mockRemoteInterceptor ??
           ((useMockRemote ?? ApiConstants.useMockRemote)
               ? MockRemoteInterceptor(
                   storageFilePath: mockStoragePath,
                   storagePathProvider: mockStoragePathProvider,
                 )
               : null) {
    final baseOptions = BaseOptions(
      baseUrl: ApiConstants.baseUrl,
      connectTimeout: ApiConstants.connectTimeout,
      receiveTimeout: ApiConstants.receiveTimeout,
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (ApiConstants.useSupabase) 'apikey': ApiConstants.supabaseAnonKey,
      },
    );

    _refreshDio = Dio(baseOptions);
    _dio = Dio(baseOptions);

    _dio.interceptors.add(
      AuthInterceptor(
        tokenStorage: tokenStorage,
        refreshDio: _refreshDio,
        onSessionExpired: onSessionExpired,
      ),
    );

    // Attach the mock server AFTER AuthInterceptor on _dio (so AuthInterceptor
    // injects Bearer headers first) and also on _refreshDio (for /auth/refresh
    // and retried requests).
    if (_mockRemoteInterceptor != null) {
      _dio.interceptors.add(_mockRemoteInterceptor);
      _refreshDio.interceptors.add(_mockRemoteInterceptor);
    }
  }

  late final Dio _dio;
  late final Dio _refreshDio;
  final MockRemoteInterceptor? _mockRemoteInterceptor;

  Dio get dio => _dio;

  /// Exposed for testing/demo controls (e.g., triggering a simulated 401).
  MockRemoteInterceptor? get mockRemoteInterceptor => _mockRemoteInterceptor;
}
