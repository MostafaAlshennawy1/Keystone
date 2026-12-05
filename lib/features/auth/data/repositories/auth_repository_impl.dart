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
  })  : _dio = dio,
        _local = localDataSource;

  /// Used when a token exists but no email was persisted (legacy sessions).
  static const String fallbackEmail = 'user@syncpulse.local';

  final Dio _dio;
  final AuthLocalDataSource _local;

  @override
  Future<({Failure? failure, String? email})> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiConstants.loginEndpoint,
        data: {'email': email, 'password': password},
      );

      final data = response.data;
      final accessToken = data?['access_token'] as String?;
      final refreshToken = data?['refresh_token'] as String?;

      if (accessToken == null ||
          accessToken.isEmpty ||
          refreshToken == null ||
          refreshToken.isEmpty) {
        return (
          failure: const ServerFailure(
            message: 'Invalid login response from server.',
          ),
          email: null,
        );
      }

      await _local.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
      await _local.saveUserEmail(email);

      return (failure: null, email: email);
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
  Future<({Failure? failure, String? email})>
      getAuthenticatedUserEmail() async {
    try {
      final token = await _local.getAccessToken();
      if (token == null || token.isEmpty) {
        return (failure: null, email: null);
      }
      final email = await _local.getUserEmail();
      return (
        failure: null,
        email: (email == null || email.isEmpty) ? fallbackEmail : email,
      );
    } on CacheException catch (e) {
      return (failure: CacheFailure(message: e.message), email: null);
    }
  }

  @override
  Future<Failure?> logout() async {
    try {
      await _local.clearAll();
      return null;
    } on CacheException catch (e) {
      return CacheFailure(message: e.message);
    }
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
        final message = _extractMessage(e.response?.data) ??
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
        return ServerFailure(
          message: e.message ?? 'Unexpected network error.',
        );
    }
  }

  String? _extractMessage(Object? data) {
    if (data is Map && data['message'] is String) {
      return data['message'] as String;
    }
    return null;
  }
}
