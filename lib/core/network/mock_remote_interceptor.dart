import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

import '../constants/api_constants.dart';

/// Stateful in-memory mock backend implemented as a Dio [Interceptor].
///
/// Keeping this at the Dio interceptor boundary allows the real [Dio],
/// [AuthInterceptor], timeouts, and [SyncService] push/pull flows to execute
/// end-to-end without requiring an external private server.
class MockRemoteInterceptor extends Interceptor {
  MockRemoteInterceptor({
    Map<String, Map<String, dynamic>>? initialTasks,
    Duration? simulatedLatency,
    this.storageFilePath,
    Future<String?> Function()? storagePathProvider,
  }) : simulatedLatency =
           simulatedLatency ??
           (kDebugMode ? const Duration(milliseconds: 250) : Duration.zero),
       _storagePathProvider = storagePathProvider,
       _tasksStore = initialTasks != null
           ? Map<String, Map<String, dynamic>>.from(initialTasks)
           : (storageFilePath == null && storagePathProvider == null
                 ? _defaultSeedTasks()
                 : <String, Map<String, dynamic>>{}),
       _initialized =
           initialTasks != null ||
           (storageFilePath == null && storagePathProvider == null);

  final Map<String, Map<String, dynamic>> _tasksStore;

  /// Artificial per-request delay (debug/demo realism only; zero in release
  /// unless explicitly provided).
  final Duration simulatedLatency;
  final String? storageFilePath;
  final Future<String?> Function()? _storagePathProvider;
  String? _providedStoragePath;
  Future<String?>? _providedPathFuture;
  Timer? _persistTimer;
  String? _ensuredDirForPath;
  String? _activeUserKey;
  bool _initialized;
  Future<void>? _loadFuture;

  /// Scopes file-backed mock persistence to the user identified by [email].
  void setActiveUser(String? email) {
    final trimmed = email?.trim().toLowerCase();
    final normalized = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    if (normalized == _activeUserKey) return;

    _activeUserKey = normalized;
    if (storageFilePath != null) {
      _initialized = false;
      _loadFuture = null;
      _tasksStore.clear();
    }
  }

  String? _pathForBase(String basePath) {
    final key = _activeUserKey;
    if (key == null || key.isEmpty) return basePath;

    final tag = _stableTag(key);
    if (basePath.endsWith('.json')) {
      final stem = basePath.substring(0, basePath.length - 5);
      return '${stem}_$tag.json';
    }
    return '${basePath}_$tag';
  }

  /// Resolves the on-disk store path, lazily asking [storagePathProvider]
  /// (e.g. the databases path) only when file-backed persistence is first
  /// needed, instead of blocking app startup on it.
  Future<String?> _resolveStorageFilePath() async {
    final direct = storageFilePath;
    if (direct != null) return _pathForBase(direct);
    final provider = _storagePathProvider;
    if (provider == null) return null;
    final cached = _providedStoragePath;
    if (cached != null) return _pathForBase(cached);
    _providedPathFuture ??= provider();
    final provided = await _providedPathFuture;
    _providedPathFuture = null;
    if (provided == null) return null;
    _providedStoragePath = provided;
    return _pathForBase(provided);
  }

  static String _stableTag(String value) {
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(value)) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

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

    await _ensureInitialized();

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
    if (method == 'POST' &&
        (path == ApiConstants.loginEndpoint ||
            path == ApiConstants.supabaseSignInEndpoint ||
            path == ApiConstants.supabaseSignUpEndpoint ||
            path == ApiConstants.supabaseResendEndpoint)) {
      final body = options.data is Map ? options.data as Map : const {};
      final rawEmail = body['email']?.toString().trim() ?? '';
      final email = rawEmail.isEmpty ? 'demo@syncpulse.app' : rawEmail;
      handler.resolve(
        Response<Map<String, dynamic>>(
          requestOptions: options,
          statusCode: 200,
          data: {
            'access_token': 'mock_access_token_v1',
            'refresh_token': 'mock_refresh_token_v1',
            'user': {'id': 'mock-user', 'email': email},
          },
        ),
      );
      return;
    }

    if (method == 'POST' &&
        (path == ApiConstants.refreshTokenEndpoint ||
            path == ApiConstants.supabaseRefreshEndpoint)) {
      final body = options.data is Map<String, dynamic>
          ? options.data as Map<String, dynamic>
          : null;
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
      handler.reject(
        _httpError(options, 401, 'Simulated expired access token'),
      );
      return;
    }

    if (authHeader == null ||
        !authHeader.startsWith('Bearer ') ||
        authHeader == 'Bearer expired_token') {
      handler.reject(_httpError(options, 401, 'Missing or expired token'));
      return;
    }

    // GET /tasks (supports ?updated_since=<iso> delta pulls)
    if (path == ApiConstants.tasksEndpoint && method == 'GET') {
      final sinceRaw = options.queryParameters['updated_since'] as String?;
      final since = sinceRaw == null ? null : DateTime.tryParse(sinceRaw);
      handler.resolve(
        Response<Map<String, dynamic>>(
          requestOptions: options,
          statusCode: 200,
          data: {
            'tasks': [
              for (final task in _tasksStore.values)
                if (since == null ||
                    !(DateTime.tryParse(
                          task['updated_at']?.toString() ?? '',
                        )?.isBefore(since) ??
                        true))
                  Map<String, dynamic>.from(task),
            ],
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
      await _persistToDisk();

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
      await _persistToDisk();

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

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    _loadFuture ??= _loadFromDisk().whenComplete(() {
      _loadFuture = null;
    });
    await _loadFuture;
  }

  Future<void> _loadFromDisk() async {
    if (_initialized) return;
    final path = await _resolveStorageFilePath();
    if (path == null) {
      _initialized = true;
      return;
    }

    var loaded = false;
    try {
      final file = File(path);
      if (await file.exists()) {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _tasksStore.clear();
          for (final entry in decoded.entries) {
            if (entry.value is Map) {
              _tasksStore[entry.key] = Map<String, dynamic>.from(
                entry.value as Map,
              );
            }
          }
          loaded = true;
        }
      }
    } catch (_) {
      // Fall back to default seed tasks if reading or parsing fails.
    }

    if (await _resolveStorageFilePath() != path) return;

    if (!loaded) {
      _tasksStore
        ..clear()
        ..addAll(_defaultSeedTasks());
      await _persistToDisk();
    }

    _initialized = true;
  }

  /// Writes the whole store to disk. In release builds writes are debounced
  /// (500 ms) so a sync pushing many tasks rewrites the file once, not once
  /// per task; debug builds persist immediately.
  Future<void> _persistToDisk() async {
    if (!kDebugMode) {
      _persistTimer?.cancel();
      _persistTimer = Timer(
        const Duration(milliseconds: 500),
        () => unawaited(_flushPendingPersist()),
      );
      return;
    }
    await _writeStoreToDisk();
  }

  Future<void> _flushPendingPersist() async {
    _persistTimer?.cancel();
    _persistTimer = null;
    await _writeStoreToDisk();
  }

  /// Writes any debounced persist immediately (e.g. before shutdown/tests).
  Future<void> flushPendingPersist() => _flushPendingPersist();

  Future<void> _writeStoreToDisk() async {
    final path = await _resolveStorageFilePath();
    if (path == null) return;
    try {
      final file = File(path);
      if (_ensuredDirForPath != path) {
        await file.parent.create(recursive: true);
        _ensuredDirForPath = path;
      }
      await file.writeAsString(jsonEncode(_tasksStore));
    } catch (_) {
      // Ignore persistence failures so mock requests still complete.
    }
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
        'category': 'work',
        'recurrence': 0,
        'subtasks': const <Map<String, dynamic>>[],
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
        'category': 'personal',
        'recurrence': 0,
        'subtasks': const <Map<String, dynamic>>[],
        'due_date': now.add(const Duration(days: 2)).toIso8601String(),
        'is_completed': false,
        'updated_at': now.subtract(const Duration(hours: 1)).toIso8601String(),
      },
    };
  }
}
