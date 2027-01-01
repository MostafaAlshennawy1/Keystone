import 'package:flutter/foundation.dart';

/// Centralized API, timeout, and storage configuration constants.
///
/// Declared `abstract final` (Dart 3) so this namespace cannot be instantiated
/// or subclassed.
abstract final class ApiConstants {
  // Supplied at build time via `--dart-define` (CI reads GitHub Secrets) or
  // `--dart-define-from-file=supabase.env.json` (local builds).
  // No hardcoded project URL or key is committed to source control.
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );

  static bool get useSupabase =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Toggle to run Keystone against the built-in stateful mock server.
  static bool get useMockRemote => kDebugMode && !useSupabase;

  /// Default base URL. Uses [supabaseUrl] when configured, an RFC 2606
  /// non-resolving `.invalid` origin in debug mock mode (never `.local`, so
  /// browsers do not trigger mDNS / Local Network prompts), or `''` in
  /// unconfigured non-debug builds.
  static String get baseUrl => useSupabase
      ? supabaseUrl
      : (useMockRemote ? 'https://mock.keystone.invalid/v1' : '');

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 15);

  // Legacy / Mock REST Endpoints
  static const String tasksEndpoint = '/tasks';
  static const String loginEndpoint = '/auth/login';
  static const String refreshTokenEndpoint = '/auth/refresh';

  // Supabase GoTrue & PostgREST Endpoints
  static const String supabaseSignInEndpoint =
      '/auth/v1/token?grant_type=password';
  static const String supabaseSignUpEndpoint = '/auth/v1/signup';
  static const String supabaseRefreshEndpoint =
      '/auth/v1/token?grant_type=refresh_token';
  static const String supabaseTasksEndpoint = '/rest/v1/tasks';
  static const String supabaseResendEndpoint = '/auth/v1/resend';

  /// Deep link Supabase redirects to after email verification (token_hash
  /// flow completes server-side, then redirects here with the session
  /// tokens in the URL fragment). Must be allow-listed under
  /// Dashboard → Authentication → URL Configuration → Redirect URLs.
  static String get authRedirectUrl =>
      kIsWeb ? Uri.base.origin : 'keystone://auth/callback';

  // Secure Storage Keys
  static const String accessTokenKey = 'keystone_access_token';
  static const String refreshTokenKey = 'keystone_refresh_token';
  static const String userEmailKey = 'keystone_user_email';
  static const String userIdKey = 'keystone_user_id';
}
