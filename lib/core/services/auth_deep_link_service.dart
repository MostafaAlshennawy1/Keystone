import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import '../../features/auth/presentation/cubit/auth_cubit.dart';

/// A parsed `keystone://auth/callback` redirect: either session tokens
/// (successful email verification) or a user-facing error message.
class AuthRedirect {
  const AuthRedirect({
    this.accessToken,
    this.refreshToken,
    this.type,
    this.errorMessage,
    this.ignored = false,
  });

  final String? accessToken;
  final String? refreshToken;
  final String? type;
  final String? errorMessage;
  final bool ignored;

  bool get isRecovery => type == 'recovery';

  bool get isSuccess =>
      !ignored &&
      accessToken != null &&
      accessToken!.isNotEmpty &&
      refreshToken != null &&
      refreshToken!.isNotEmpty;
}

/// Parses Supabase auth redirects strictly for `keystone://auth/callback`.
///
/// Security (Items 6 & 7):
/// - Ignores any URI whose scheme/host/path does not match exactly.
/// - Never accepts `access_token` or `refresh_token` from URL query parameters;
///   only reads session tokens from the URI fragment (`#...`).
/// - Preserves the link `type` (`signup`, `recovery`, `invite`, etc.).
AuthRedirect parseAuthRedirect(String link) {
  final Uri uri;
  try {
    uri = Uri.parse(link);
  } catch (_) {
    return const AuthRedirect(ignored: true);
  }

  // Strict route check: only keystone://auth/callback is accepted.
  if (!kIsWeb &&
      (uri.scheme != 'keystone' ||
          uri.host != 'auth' ||
          uri.path != '/callback')) {
    return const AuthRedirect(ignored: true);
  }

  // Tokens are read ONLY from the fragment, never from queryParameters.
  final fragmentParams = <String, String>{};
  if (uri.fragment.isNotEmpty) {
    try {
      fragmentParams.addAll(Uri.splitQueryString(uri.fragment));
    } catch (_) {
      return const AuthRedirect(errorMessage: 'Invalid verification link.');
    }
  }

  final errorCode = fragmentParams['error_code'] ?? uri.queryParameters['error_code'];
  final errorDescription =
      fragmentParams['error_description'] ??
      uri.queryParameters['error_description'];
  if (fragmentParams.containsKey('error') ||
      fragmentParams.containsKey('error_code') ||
      uri.queryParameters.containsKey('error') ||
      uri.queryParameters.containsKey('error_code')) {
    final message = switch (errorCode) {
      'otp_expired' =>
        'This verification link has expired or was already used. '
            'Request a new one below.',
      _ =>
        errorDescription != null && errorDescription.isNotEmpty
            ? 'Verification failed: $errorDescription'
            : 'Verification failed. Request a new verification email below.',
    };
    return AuthRedirect(errorMessage: message);
  }

  final accessToken = fragmentParams['access_token'];
  final refreshToken = fragmentParams['refresh_token'];
  if (accessToken == null ||
      accessToken.isEmpty ||
      refreshToken == null ||
      refreshToken.isEmpty) {
    return const AuthRedirect(ignored: true);
  }

  return AuthRedirect(
    accessToken: accessToken,
    refreshToken: refreshToken,
    type: fragmentParams['type'],
  );
}

/// Receives `keystone://auth/callback` deep links from the native side
/// (cold start via `getInitialLink`, warm start via `onAuthLink` events)
/// and forwards them to [AuthCubit].
class AuthDeepLinkService {
  AuthDeepLinkService({
    required AuthCubit authCubit,
    MethodChannel channel = const MethodChannel(channelName),
  }) : _authCubit = authCubit,
       _channel = channel;

  static const String channelName = 'keystone/auth_link';

  final AuthCubit _authCubit;
  final MethodChannel _channel;

  /// Error from the cold-start link, surfaced after the first frame so the
  /// login screen snackbar/banner can show it.
  String? pendingErrorMessage;

  bool _initialized = false;

  /// Handles the link the app was cold-started with, if any. Awaited in
  /// `main()` before `runApp` so a verified session is already persisted
  /// when the auth status check runs.
  Future<void> handleInitialLink() async {
    String? link;
    if (kIsWeb) {
      final uri = Uri.base;
      final hasAuthParams =
          uri.fragment.contains('access_token=') ||
          uri.fragment.contains('error=') ||
          uri.queryParameters.containsKey('error') ||
          uri.queryParameters.containsKey('error_code');
      if (hasAuthParams) {
        link = uri.toString();
      }
    } else {
      try {
        link = await _channel.invokeMethod<String>('getInitialLink');
      } on MissingPluginException {
        return;
      } on PlatformException {
        return;
      }
    }
    if (link == null || link.isEmpty) return;
    await _handleLink(link, stashErrors: true);
  }

  /// Subscribes to warm-start links (app already running).
  void init() {
    if (_initialized || kIsWeb) return;
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onAuthLink') {
        final link = call.arguments as String?;
        if (link != null && link.isNotEmpty) {
          await _handleLink(link, stashErrors: false);
        }
      }
    });
  }

  Future<void> _handleLink(String link, {required bool stashErrors}) async {
    final redirect = parseAuthRedirect(link);
    // Item 7: ignore non-matching deep links silently without signing in.
    if (redirect.ignored) return;
    if (redirect.isSuccess) {
      // Item 6: recovery links persist the session and force the password-reset
      // screen instead of granting immediate app access.
      if (redirect.isRecovery) {
        await _authCubit.handlePasswordRecovery(
          accessToken: redirect.accessToken!,
          refreshToken: redirect.refreshToken!,
        );
        return;
      }
      await _authCubit.handleEmailConfirmed(
        accessToken: redirect.accessToken!,
        refreshToken: redirect.refreshToken!,
      );
    } else {
      final message = redirect.errorMessage ?? 'Verification failed.';
      if (stashErrors) {
        pendingErrorMessage = message;
      } else {
        _authCubit.handleAuthRedirectError(message);
      }
    }
  }

  Future<void> dispose() async {
    _channel.setMethodCallHandler(null);
    _initialized = false;
  }
}
