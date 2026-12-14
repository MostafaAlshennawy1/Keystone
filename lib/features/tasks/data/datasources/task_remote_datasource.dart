import 'package:dio/dio.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/errors/exceptions.dart';
import '../models/task_model.dart';

/// Contract for remote REST operations on tasks.
abstract interface class TaskRemoteDataSource {
  Future<List<TaskModel>> fetchTasks();

  Future<TaskModel> upsertTask(TaskModel task);

  Future<void> deleteTask(String id);
}

/// Dio-backed implementation of [TaskRemoteDataSource].
class TaskRemoteDataSourceImpl implements TaskRemoteDataSource {
  TaskRemoteDataSourceImpl(this._dio);

  final Dio _dio;

  @override
  Future<List<TaskModel>> fetchTasks() => _guard(() async {
        final response = await _dio.get<Map<String, dynamic>>(
          ApiConstants.tasksEndpoint,
        );
        final data = response.data;
        final rawTasks = data?['tasks'] as List<dynamic>? ?? const [];
        return rawTasks
            .map(
              (item) => TaskModel.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList();
      });

  @override
  Future<TaskModel> upsertTask(TaskModel task) => _guard(() async {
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
      throw ServerException(
        message: serverMessage ?? e.message ?? 'Remote request failed.',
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
    if (data is Map && data['message'] is String) {
      return data['message'] as String;
    }
    return null;
  }
}
