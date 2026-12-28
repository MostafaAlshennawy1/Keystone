import 'package:dio/dio.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/errors/exceptions.dart';
import '../models/task_model.dart';

/// Contract for remote REST operations on tasks.
abstract interface class TaskRemoteDataSource {
  /// Fetches tasks, optionally only those updated at/after [updatedSince]
  /// (delta pull; null fetches the full snapshot).
  Future<List<TaskModel>> fetchTasks({DateTime? updatedSince});

  Future<TaskModel> upsertTask(TaskModel task);

  Future<void> deleteTask(String id);
}

/// Dio-backed implementation of [TaskRemoteDataSource].
class TaskRemoteDataSourceImpl implements TaskRemoteDataSource {
  TaskRemoteDataSourceImpl(this._dio, {Future<String?> Function()? getUserId})
    : _getUserId = getUserId;

  final Dio _dio;
  final Future<String?> Function()? _getUserId;

  @override
  Future<List<TaskModel>> fetchTasks({DateTime? updatedSince}) => _guard(
    () async {
      if (ApiConstants.useSupabase) {
        const pageSize = 500;
        final all = <TaskModel>[];
        var offset = 0;
        while (true) {
          final response = await _dio.get<List<dynamic>>(
            ApiConstants.supabaseTasksEndpoint,
            queryParameters: {
              'select': '*',
              'order': 'updated_at.asc,id.asc',
              'limit': pageSize,
              'offset': offset,
              if (updatedSince != null)
                'updated_at': 'gte.${updatedSince.toUtc().toIso8601String()}',
            },
          );
          final raw = response.data ?? const [];
          for (final item in raw.whereType<Map<dynamic, dynamic>>()) {
            final map = Map<String, dynamic>.from(item);
            // Item 22: skip malformed rows instead of turning them into blank tasks.
            final id = map['id'];
            final title = map['title'];
            if (id is! String ||
                id.trim().isEmpty ||
                title is! String ||
                title.trim().isEmpty) {
              continue;
            }
            try {
              all.add(TaskModel.fromJson(map));
            } catch (_) {
              continue;
            }
          }
          if (raw.length < pageSize) break;
          offset += pageSize;
        }
        return all;
      }

      final response = await _dio.get<Map<String, dynamic>>(
        ApiConstants.tasksEndpoint,
        queryParameters: updatedSince == null
            ? null
            : {'updated_since': updatedSince.toUtc().toIso8601String()},
      );
      final data = response.data;
      final rawTasks = data?['tasks'] as List<dynamic>? ?? const [];
      return rawTasks
          .whereType<Map<dynamic, dynamic>>()
          .map((item) => TaskModel.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    },
  );

  @override
  Future<TaskModel> upsertTask(TaskModel task) => _guard(() async {
    if (ApiConstants.useSupabase) {
      final userId = await _getUserId?.call();
      final response = await _dio.post<List<dynamic>>(
        ApiConstants.supabaseTasksEndpoint,
        queryParameters: const {'on_conflict': 'id'},
        data: [task.toJson(userId: userId)],
        options: Options(
          headers: const {
            'Prefer': 'resolution=merge-duplicates,return=representation',
          },
        ),
      );
      final list = response.data;
      if (list != null && list.isNotEmpty && list.first is Map) {
        return TaskModel.fromJson(Map<String, dynamic>.from(list.first as Map));
      }
      return task.copyWith(isSynced: true);
    }

    final response = await _dio.put<Map<String, dynamic>>(
      '${ApiConstants.tasksEndpoint}/${task.id}',
      data: task.toJson(),
    );
    final data = response.data;
    if (data == null) {
      throw const ServerException(
        message: 'Empty response from server while upserting task.',
      );
    }
    return TaskModel.fromJson(data);
  });

  @override
  Future<void> deleteTask(String id) => _guard(() async {
    if (ApiConstants.useSupabase) {
      await _dio.delete<dynamic>(
        ApiConstants.supabaseTasksEndpoint,
        queryParameters: {'id': 'eq.$id'},
      );
      return;
    }
    await _dio.delete<dynamic>('${ApiConstants.tasksEndpoint}/$id');
  });

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (e) {
      final serverMessage = _extractErrorMessage(e);
      if (e.response?.statusCode == 401) {
        throw UnauthorizedException(
          message: serverMessage ?? 'Session expired. Please sign in again.',
        );
      }
      final fallbackMessage = switch (e.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout => 'Request timed out.',
        DioExceptionType.connectionError => 'Unable to reach server.',
        _ => e.message ?? 'Remote request failed.',
      };
      throw ServerException(
        message: serverMessage ?? fallbackMessage,
        statusCode: e.response?.statusCode,
      );
    } on ServerException {
      rethrow;
    } catch (e) {
      throw ServerException(message: 'Unexpected remote error: $e');
    }
  }

  String? _extractErrorMessage(DioException e) {
    final data = e.response?.data;
    if (data is Map) {
      final msg = data['message'] ?? data['msg'] ?? data['error_description'];
      if (msg is String && msg.isNotEmpty) {
        final code = data['code']?.toString();
        final details = data['details']?.toString();
        final buffer = StringBuffer();
        if (code != null && code.isNotEmpty) {
          buffer.write('[$code] ');
        }
        buffer.write(msg);
        if (details != null && details.isNotEmpty && details != 'null') {
          buffer.write(' — $details');
        }
        return buffer.toString();
      }
    }
    return null;
  }
}
