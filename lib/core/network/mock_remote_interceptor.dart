import 'package:dio/dio.dart';

import '../constants/api_constants.dart';

/// Stateful in-memory mock backend implemented as a Dio [Interceptor].
///
/// Keeping this at the Dio interceptor boundary allows the real [Dio],
/// [AuthInterceptor], timeouts, and [SyncService] push/pull flows to execute
/// end-to-end without requiring an external private server.
class MockRemoteInterceptor extends Interceptor {
  MockRemoteInterceptor({
    Map<String, Map<String, dynamic>>? initialTasks,
    this.simulatedLatency = const Duration(milliseconds: 250),
  }) : _tasksStore = initialTasks != null
            ? Map<String, Map<String, dynamic>>.from(initialTasks)
            : _defaultSeedTasks();

  final Map<String, Map<String, dynamic>> _tasksStore;
  final Duration simulatedLatency;

  /// Toggles for demonstrating/testing 401 token refresh and network failures.
  bool simulateNext401 = false;
  bool forceNetworkFailure = false;

  /// Read-only view of remote state (helpful for diagnostics and tests).
  Map<String, Map<String, dynamic>> get remoteSnapshot =>
      Map<String, Map<String, dynamic>>.unmodifiable(_tasksStore);

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (simulatedLatency > Duration.zero) {
      await Future<void>.delayed(simulatedLatency);
    }

    if (forceNetworkFailure) {
      handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          message: 'Simulated network failure',
        ),
      );
      return;
    }

    final path = options.path;
    final method = options.method.toUpperCase();

    // Auth endpoints do not require an existing access token.
    if (path == ApiConstants.loginEndpoint && method == 'POST') {
      handler.resolve(
        Response<Map<String, dynamic>>(
          requestOptions: options,
          statusCode: 200,
          data: {
            'access_token': 'mock_access_token_v1',
            'refresh_token': 'mock_refresh_token_v1',
          },
        ),
      );
      return;
    }

    if (path == ApiConstants.refreshTokenEndpoint && method == 'POST') {
      final body = options.data as Map<String, dynamic>?;
      final refreshToken = body?['refresh_token'] as String?;

      if (refreshToken == null ||
          refreshToken.isEmpty ||
          refreshToken == 'invalid_refresh_token') {
        handler.reject(
          _httpError(options, 401, 'Invalid or expired refresh token'),
        );
        return;
      }

      handler.resolve(
        Response<Map<String, dynamic>>(
          requestOptions: options,
          statusCode: 200,
          data: {
            'access_token':
                'mock_access_token_${DateTime.now().millisecondsSinceEpoch}',
            'refresh_token':
                'mock_refresh_token_${DateTime.now().millisecondsSinceEpoch}',
          },
        ),
      );
      return;
    }

    // Protected task endpoints: verify Authorization header.
    final authHeader = options.headers['Authorization'] as String?;
    if (simulateNext401) {
      simulateNext401 = false;
      handler.reject(_httpError(options, 401, 'Simulated expired access token'));
      return;
    }

    if (authHeader == null ||
        !authHeader.startsWith('Bearer ') ||
        authHeader == 'Bearer expired_token') {
      handler.reject(_httpError(options, 401, 'Missing or expired token'));
      return;
    }

    // GET /tasks
    if (path == ApiConstants.tasksEndpoint && method == 'GET') {
      handler.resolve(
        Response<Map<String, dynamic>>(
          requestOptions: options,
          statusCode: 200,
          data: {
            'tasks': _tasksStore.values
                .map((task) => Map<String, dynamic>.from(task))
                .toList(),
          },
        ),
      );
      return;
    }

    // PUT /tasks/:id (idempotent upsert keyed by client UUID)
    if (path.startsWith('${ApiConstants.tasksEndpoint}/') && method == 'PUT') {
      final id = path.substring('${ApiConstants.tasksEndpoint}/'.length);
      final payload = Map<String, dynamic>.from(
        options.data as Map<String, dynamic>,
      );
      payload['id'] = id;
      _tasksStore[id] = payload;

      handler.resolve(
        Response<Map<String, dynamic>>(
          requestOptions: options,
          statusCode: 200,
          data: Map<String, dynamic>.from(payload),
        ),
      );
      return;
    }

    // DELETE /tasks/:id (idempotent delete)
    if (path.startsWith('${ApiConstants.tasksEndpoint}/') &&
        method == 'DELETE') {
      final id = path.substring('${ApiConstants.tasksEndpoint}/'.length);
      _tasksStore.remove(id);

      handler.resolve(
        Response<Map<String, dynamic>>(
          requestOptions: options,
          statusCode: 200,
          data: {'deleted': true, 'id': id},
        ),
      );
      return;
    }

    handler.reject(_httpError(options, 404, 'Mock endpoint not found: $path'));
  }

  DioException _httpError(
    RequestOptions options,
    int statusCode,
    String message,
  ) {
    return DioException(
      requestOptions: options,
      type: DioExceptionType.badResponse,
      response: Response<Map<String, dynamic>>(
        requestOptions: options,
        statusCode: statusCode,
        data: {'message': message},
      ),
      message: message,
    );
  }

  static Map<String, Map<String, dynamic>> _defaultSeedTasks() {
    final now = DateTime.now().toUtc();
    return {
      'seed-task-001': {
        'id': 'seed-task-001',
        'title': 'Review Offline-First Sync Architecture',
        'description':
            'Walk through SQLite soft deletes, Push/Pull phases, and Last-Write-Wins.',
        'priority': 2,
        'due_date': now.add(const Duration(days: 1)).toIso8601String(),
        'is_completed': false,
        'updated_at': now.subtract(const Duration(hours: 2)).toIso8601String(),
      },
      'seed-task-002': {
        'id': 'seed-task-002',
        'title': 'Test Airplane Mode Sync Queue',
        'description':
            'Create or edit tasks while offline, then reconnect to verify automatic sync.',
        'priority': 1,
        'due_date': now.add(const Duration(days: 2)).toIso8601String(),
        'is_completed': false,
        'updated_at': now.subtract(const Duration(hours: 1)).toIso8601String(),
      },
    };
  }
}
