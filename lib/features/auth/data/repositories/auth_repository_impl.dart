import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/errors/exceptions.dart';
import '../../../../core/errors/failures.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_local_datasource.dart';

/// Default [AuthRepository] backed by [Dio] and [AuthLocalDataSource].
///
/// Converts low-level [DioException]/[CacheException] errors into domain
/// [Failure]s so the presentation layer never sees transport details.
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({
    required Dio dio,
    required AuthLocalDataSource localDataSource,
    Future<void> Function(String? email)? onUserChanged,
    Future<SignOutSyncReport> Function()? onPushBeforeLogout,
    Future<void> Function()? onBeforeLogout,
    Future<void> Function()? onDeleteLocalData,
    bool? useSupabase,
  }) : _dio = dio,
       _local = localDataSource,
       _onUserChanged = onUserChanged,
       _onPushBeforeLogout = onPushBeforeLogout,
       _onBeforeLogout = onBeforeLogout,
       _onDeleteLocalData = onDeleteLocalData,
       _useSupabaseOverride = useSupabase;

  /// Used when a token exists but no email was persisted (legacy sessions).
  static const String fallbackEmail = 'user@keystone.local';

  final Dio _dio;
  final AuthLocalDataSource _local;
  final Future<void> Function(String? email)? _onUserChanged;
  final Future<SignOutSyncReport> Function()? _onPushBeforeLogout;
  final Future<void> Function()? _onBeforeLogout;
  final Future<void> Function()? _onDeleteLocalData;
  final bool? _useSupabaseOverride;

  bool get _useSupabase => _useSupabaseOverride ?? ApiConstants.useSupabase;

  @override
  Future<({Failure? failure, String? email})> login({
    required String email,
    required String password,
  }) async {
    try {
      final normalizedEmail = email.trim();
      final endpoint = _useSupabase
          ? ApiConstants.supabaseSignInEndpoint
          : ApiConstants.loginEndpoint;

      final response = await _dio.post<Map<String, dynamic>>(
        endpoint,
        data: {'email': normalizedEmail, 'password': password},
      );

      final data = response.data;
      final accessToken = data?['access_token'] as String?;
      final refreshToken = data?['refresh_token'] as String?;
      final user = data?['user'];
      final userId = user is Map ? user['id']?.toString() : null;

      if (accessToken == null || accessToken.isEmpty) {
        return (
          failure: const ServerFailure(
            message: 'Invalid login response from server.',
          ),
          email: null,
        );
      }

      await _local.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken ?? '',
      );
      await _local.saveUserEmail(normalizedEmail);
      if (userId != null && userId.isNotEmpty) {
        await _local.saveUserId(userId);
      }
      await _onUserChanged?.call(normalizedEmail);

      return (failure: null, email: normalizedEmail);
    } on DioException catch (e) {
      return (failure: _mapDioException(e), email: null);
    } on CacheException catch (e) {
      return (failure: CacheFailure(message: e.message), email: null);
    } on ServerException catch (e) {
      return (
        failure: ServerFailure(message: e.message, statusCode: e.statusCode),
        email: null,
      );
    }
  }

  @override
  Future<({Failure? failure, String? email, bool needsEmailConfirmation})>
  signUp({required String email, required String password}) async {
    try {
      final normalizedEmail = email.trim();
      final endpoint = _useSupabase
          ? ApiConstants.supabaseSignUpEndpoint
          : ApiConstants.loginEndpoint;

      final response = await _dio.post<Map<String, dynamic>>(
        endpoint,
        // GoTrue's REST API reads redirect_to from the query string, not from
        // an `options.email_redirect_to` body field (which is JS-SDK syntax).
        queryParameters: _useSupabase
            ? {'redirect_to': ApiConstants.authRedirectUrl}
            : null,
        data: {'email': normalizedEmail, 'password': password},
      );

      final data = response.data;
      final accessToken = data?['access_token'] as String?;
      final refreshToken = data?['refresh_token'] as String?;
      final user = data?['user'];
      final userId = user is Map ? user['id']?.toString() : null;

      if (accessToken == null || accessToken.isEmpty) {
        // Persist the pending email so the verification deep link handler
        // can resolve the account even if JWT claims are unavailable.
        await _local.saveUserEmail(normalizedEmail);
        final pendingUserId = data?['id']?.toString();
        if (pendingUserId != null && pendingUserId.isNotEmpty) {
          await _local.saveUserId(pendingUserId);
        }
        return (
          failure: null,
          email: normalizedEmail,
          needsEmailConfirmation: true,
        );
      }

      await _local.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken ?? '',
      );
      await _local.saveUserEmail(normalizedEmail);
      if (userId != null && userId.isNotEmpty) {
        await _local.saveUserId(userId);
      }
      await _onUserChanged?.call(normalizedEmail);

      return (
        failure: null,
        email: normalizedEmail,
        needsEmailConfirmation: false,
      );
    } on DioException catch (e) {
      return (
        failure: _mapDioException(e),
        email: null,
        needsEmailConfirmation: false,
      );
    } on CacheException catch (e) {
      return (
        failure: CacheFailure(message: e.message),
        email: null,
        needsEmailConfirmation: false,
      );
    } on ServerException catch (e) {
      return (
        failure: ServerFailure(message: e.message, statusCode: e.statusCode),
        email: null,
        needsEmailConfirmation: false,
      );
    }
  }

  @override
  Future<Failure?> resendConfirmationEmail(String email) async {
    try {
      await _dio.post<dynamic>(
        ApiConstants.supabaseResendEndpoint,
        queryParameters: _useSupabase
            ? {'redirect_to': ApiConstants.authRedirectUrl}
            : null,
        data: {'type': 'signup', 'email': email.trim()},
      );
      return null;
    } on DioException catch (e) {
      return _mapDioException(e);
    } on CacheException catch (e) {
      return CacheFailure(message: e.message);
    }
  }

  @override
  Future<({Failure? failure, String? email})> completeEmailConfirmation({
    required String accessToken,
    required String refreshToken,
  }) async {
    try {
      await _local.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );

      // The redirect fragment carries no user object; the email/user id
      // live in the access-token JWT claims (fall back to the email stored
      // at sign-up time).
      final claims = _decodeJwtClaims(accessToken);
      final claimEmail = claims['email'] as String?;
      final userId = claims['sub'] as String?;
      final storedEmail = claimEmail ?? await _local.getUserEmail();
      final resolvedEmail = (storedEmail == null || storedEmail.isEmpty)
          ? fallbackEmail
          : storedEmail;

      await _local.saveUserEmail(resolvedEmail);
      if (userId != null && userId.isNotEmpty) {
        await _local.saveUserId(userId);
      }
      await _onUserChanged?.call(resolvedEmail);
      return (failure: null, email: resolvedEmail);
    } on CacheException catch (e) {
      return (failure: CacheFailure(message: e.message), email: null);
    }
  }

  /// Best-effort decode of JWT claims (no signature verification needed —
  /// the token arrives directly from Supabase over the redirect).
  Map<String, dynamic> _decodeJwtClaims(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return const {};
      var payload = parts[1];
      final remainder = payload.length % 4;
      if (remainder != 0) payload += '=' * (4 - remainder);
      final decoded = utf8.decode(base64Url.decode(payload));
      final map = jsonDecode(decoded);
      return map is Map<String, dynamic>
          ? map
          : Map<String, dynamic>.from(map as Map);
    } catch (_) {
      return const {};
    }
  }

  @override
  Future<({Failure? failure, String? email})>
  getAuthenticatedUserEmail() async {
    try {
      final token = await _local.getAccessToken();
      if (token == null || token.isEmpty) {
        return (failure: null, email: null);
      }
      final email = await _local.getUserEmail();
      final resolvedEmail = (email == null || email.isEmpty)
          ? fallbackEmail
          : email;
      await _onUserChanged?.call(resolvedEmail);
      return (failure: null, email: resolvedEmail);
    } on CacheException catch (e) {
      return (failure: CacheFailure(message: e.message), email: null);
    }
  }

  @override
  Future<Failure?> requestPasswordReset(String email) async {
    if (ApiConstants.useMockRemote) {
      return null;
    }
    try {
      final normalizedEmail = email.trim();
      await _dio.post<dynamic>(
        '/auth/v1/recover',
        queryParameters: _useSupabase
            ? {'redirect_to': ApiConstants.authRedirectUrl}
            : null,
        data: {
          'email': normalizedEmail,
          if (_useSupabase)
            'redirect_to': ApiConstants.authRedirectUrl,
        },
      );
      return null;
    } on DioException catch (e) {
      return _mapDioException(e);
    } on CacheException catch (e) {
      return CacheFailure(message: e.message);
    }
  }

  @override
  Future<Failure?> updatePassword(String newPassword) async {
    try {
      // AuthInterceptor skips attaching Authorization on /auth/* paths, so
      // attach the recovery session's Bearer token explicitly for GoTrue.
      final token = await _local.getAccessToken();
      if (token == null || token.isEmpty) {
        return const ServerFailure(
          message: 'Password reset session expired. Request a new reset link.',
        );
      }
      await _dio.put<dynamic>(
        '/auth/v1/user',
        data: {'password': newPassword},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      return null;
    } on DioException catch (e) {
      return _mapDioException(e);
    } on CacheException catch (e) {
      return CacheFailure(message: e.message);
    } catch (e) {
      return ServerFailure(message: 'Failed to update password: $e');
    }
  }

  @override
  Future<SignOutSyncReport> prepareSignOut() async {
    final push = _onPushBeforeLogout;
    if (push == null) return const SignOutSyncReport();
    try {
      return await push();
    } catch (e) {
      return SignOutSyncReport(pushError: e.toString());
    }
  }

  @override
  Future<Failure?> deleteAccount() async {
    if (!ApiConstants.useMockRemote) {
      try {
        await _dio.post<dynamic>('/rest/v1/rpc/delete_user_account');
      } on DioException catch (e) {
        // Never swallow 404 or any other failure: if the RPC is missing or
        // fails, report the error and delete nothing locally.
        return _mapDioException(e);
      } on CacheException catch (e) {
        return CacheFailure(message: e.message);
      } catch (e) {
        return ServerFailure(message: 'Failed to delete account: $e');
      }
    }

    // Remote deletion succeeded: now remove local DB files, tokens, and session.
    Failure? firstFailure;

    Future<void> runStep(Future<void> Function() step) async {
      try {
        await step();
      } on CacheException catch (e) {
        firstFailure ??= CacheFailure(message: e.message);
      } catch (e) {
        firstFailure ??= CacheFailure(message: e.toString());
      }
    }

    await runStep(() async => _onBeforeLogout?.call());
    await runStep(() async => _onDeleteLocalData?.call());
    await runStep(_local.clearAll);
    await runStep(() async => _onUserChanged?.call(null));
    return firstFailure;
  }

  @override
  Future<Failure?> logout() async {
    Failure? firstFailure;

    Future<void> runStep(Future<void> Function() step) async {
      try {
        await step();
      } on CacheException catch (e) {
        firstFailure ??= CacheFailure(message: e.message);
      } catch (e) {
        firstFailure ??= CacheFailure(message: e.toString());
      }
    }

    // Item 8: best-effort server-side session revocation before clearing
    // local tokens so a copied refresh token cannot keep working.
    if (!ApiConstants.useMockRemote && _useSupabase) {
      try {
        final token = await _local.getAccessToken();
        if (token != null && token.isNotEmpty) {
          await _dio.post<dynamic>(
            '/auth/v1/logout',
            options: Options(
              headers: {'Authorization': 'Bearer $token'},
              validateStatus: (s) => s != null && s < 500,
            ),
          );
        }
      } catch (_) {
        // Offline or server unavailable: still complete local sign-out.
      }
    }

    // Keep the per-user SQLite file intact so signing back in restores any
    // unsynced local work. Only stop background hooks, clear tokens, and
    // detach the active DB handle.
    await runStep(() async => _onBeforeLogout?.call());
    await runStep(_local.clearAll);
    await runStep(() async => _onUserChanged?.call(null));
    return firstFailure;
  }

  Failure _mapDioException(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const NetworkFailure(
          message: 'Unable to reach the server. Check your connection.',
        );
      case DioExceptionType.badResponse:
        final statusCode = e.response?.statusCode;
        final message =
            _extractMessage(e.response?.data) ??
            'Request failed (${statusCode ?? 'unknown'}).';
        if (statusCode == 401 || statusCode == 403) {
          return AuthFailure(message: message);
        }
        return ServerFailure(message: message, statusCode: statusCode);
      case DioExceptionType.cancel:
        return const ServerFailure(message: 'Request was cancelled.');
      case DioExceptionType.badCertificate:
      case DioExceptionType.transformTimeout:
      case DioExceptionType.unknown:
        final inner = e.error;
        if (inner is UnauthorizedException) {
          return AuthFailure(message: inner.message);
        }
        if (inner is ServerException) {
          return ServerFailure(
            message: inner.message,
            statusCode: inner.statusCode,
          );
        }
        return ServerFailure(message: e.message ?? 'Unexpected network error.');
    }
  }

  String? _extractMessage(Object? data) {
    if (data is Map) {
      final msg = data['error_description'] ?? data['msg'] ?? data['message'];
      if (msg is String && msg.isNotEmpty) {
        return msg;
      }
    }
    return null;
  }
}
