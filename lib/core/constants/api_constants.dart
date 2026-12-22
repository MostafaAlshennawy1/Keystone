import 'package:flutter/foundation.dart';

/// Centralized API, timeout, and storage configuration constants.
///
/// Declared `abstract final` (Dart 3) so this namespace cannot be instantiated
/// or subclassed.
abstract final class ApiConstants {
  // Defaults mirror supabase.env.json so release builds installed on a
  // real phone connect to Supabase without --dart-define-from-file.
  // Explicit dart-defines still override these. The anon key is a
  // publishable key: access is enforced by RLS (see supabase_schema.sql).
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://hrlcortxhwajzxlcquuh.supabase.co',
  );
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_Ma3Lj6mQoeI_xm__mFpEoA_X0EJpQub',
  );

  static bool get useSupabase =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Toggle to run SyncPulse against the built-in stateful mock server.
  static bool get useMockRemote => kDebugMode && !useSupabase;

  /// Default base URL. When [useMockRemote] is true, [MockRemoteInterceptor]
  /// intercepts requests in-memory so the app works without a live server.
  static String get baseUrl =>
      useSupabase ? supabaseUrl : 'https://api.syncpulse.local/v1';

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
      kIsWeb ? Uri.base.origin : 'syncpulse://auth/callback';

  // Secure Storage Keys
  static const String accessTokenKey = 'syncpulse_access_token';
  static const String refreshTokenKey = 'syncpulse_refresh_token';
  static const String userEmailKey = 'syncpulse_user_email';
  static const String userIdKey = 'syncpulse_user_id';
}
