import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import '../../features/auth/presentation/cubit/auth_cubit.dart';

/// A parsed `syncpulse://auth/callback` redirect: either session tokens
/// (successful email verification) or a user-facing error message.
class AuthRedirect {
  const AuthRedirect({this.accessToken, this.refreshToken, this.errorMessage});

  final String? accessToken;
  final String? refreshToken;
  final String? errorMessage;

  bool get isSuccess =>
      accessToken != null &&
      accessToken!.isNotEmpty &&
      refreshToken != null &&
      refreshToken!.isNotEmpty;
}

/// Parses Supabase auth redirects. On success GoTrue redirects to the
/// `email_redirect_to` URL with tokens in the fragment
/// (`#access_token=…&refresh_token=…&type=signup`); on failure the fragment
/// carries `error=access_denied&error_code=otp_expired&…`.
AuthRedirect parseAuthRedirect(String link) {
  final Uri uri;
  try {
    uri = Uri.parse(link);
  } catch (_) {
    return const AuthRedirect(errorMessage: 'Invalid verification link.');
  }

  final params = <String, String>{...uri.queryParameters};
  if (uri.fragment.isNotEmpty) {
    try {
      params.addAll(Uri.splitQueryString(uri.fragment));
    } catch (_) {
      // Malformed fragment; fall through with query params only.
    }
  }

  final errorCode = params['error_code'];
  final errorDescription = params['error_description'];
  if (params.containsKey('error') || params.containsKey('error_code')) {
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

  return AuthRedirect(
    accessToken: params['access_token'],
    refreshToken: params['refresh_token'],
    errorMessage: params.containsKey('access_token')
        ? null
        : 'This verification link did not contain a session. '
              'Request a new verification email below.',
  );
}

/// Receives `syncpulse://auth/callback` deep links from the native side
/// (cold start via `getInitialLink`, warm start via `onAuthLink` events)
/// and forwards them to [AuthCubit].
class AuthDeepLinkService {
  AuthDeepLinkService({
    required AuthCubit authCubit,
    MethodChannel channel = const MethodChannel(channelName),
  }) : _authCubit = authCubit,
       _channel = channel;

  static const String channelName = 'syncpulse/auth_link';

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
    if (redirect.isSuccess) {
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
