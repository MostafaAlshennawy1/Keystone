/// Centralized API, timeout, and storage configuration constants.
///
/// Declared `abstract final` (Dart 3) so this namespace cannot be instantiated
/// or subclassed.
abstract final class ApiConstants {
  /// Default base URL. When [useMockRemote] is true, [MockRemoteInterceptor]
  /// intercepts requests in-memory so the app works without a live server.
  static const String baseUrl = 'https://api.syncpulse.local/v1';

  /// Toggle to run SyncPulse against the built-in stateful mock server.
  static const bool useMockRemote = true;

  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration receiveTimeout = Duration(seconds: 10);

  // REST Endpoints
  static const String tasksEndpoint = '/tasks';
  static const String loginEndpoint = '/auth/login';
  static const String refreshTokenEndpoint = '/auth/refresh';

  // Secure Storage Keys
  static const String accessTokenKey = 'syncpulse_access_token';
  static const String refreshTokenKey = 'syncpulse_refresh_token';
  static const String userEmailKey = 'syncpulse_user_email';
}
