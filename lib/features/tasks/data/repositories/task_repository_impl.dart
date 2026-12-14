import 'package:uuid/uuid.dart';

import '../../../../core/errors/exceptions.dart';
import '../../../../core/errors/failures.dart';
import '../../domain/entities/task_entity.dart';
import '../../domain/repositories/task_repository.dart';
import '../datasources/task_local_datasource.dart';
import '../models/task_model.dart';

/// Local-first [TaskRepository] backed exclusively by [TaskLocalDataSource].
///
/// Writes mark `isSynced: false` and stamp UTC `updatedAt` timestamps so the
/// sync engine can push pending changes independently.
class TaskRepositoryImpl implements TaskRepository {
  TaskRepositoryImpl({
    required TaskLocalDataSource localDataSource,
    Uuid? uuid,
  })  : _localDataSource = localDataSource,
        _uuid = uuid ?? const Uuid();

  final TaskLocalDataSource _localDataSource;
  final Uuid _uuid;

  @override
  Future<({Failure? failure, List<TaskEntity>? tasks})> getTasks() async {
    try {
      final models = await _localDataSource.getActiveTasks();
      return (
        failure: null,
        tasks: models.map((model) => model.toEntity()).toList(),
      );
    } on CacheException catch (e) {
      return (failure: CacheFailure(message: e.message), tasks: null);
    }
  }

  @override
  Future<({Failure? failure, TaskEntity? task})> getTaskById(String id) async {
    try {
      final model = await _localDataSource.getTaskById(id);
      if (model == null || model.isDeleted) {
        return (failure: null, task: null);
      }
      return (failure: null, task: model.toEntity());
    } on CacheException catch (e) {
      return (failure: CacheFailure(message: e.message), task: null);
    }
  }

  @override
  Future<({Failure? failure, TaskEntity? task})> createTask({
    required String title,
    String? description,
    required TaskPriority priority,
    DateTime? dueDate,
  }) async {
    try {
      final task = TaskModel(
        id: _uuid.v4(),
        title: title,
        description: description,
        priority: priority,
        dueDate: dueDate?.toUtc(),
        isCompleted: false,
        isSynced: false,
        isDeleted: false,
        updatedAt: DateTime.now().toUtc(),
      );
      await _localDataSource.upsertTask(task);
      return (failure: null, task: task.toEntity());
    } on CacheException catch (e) {
      return (failure: CacheFailure(message: e.message), task: null);
    }
  }

  @override
  Future<({Failure? failure, TaskEntity? task})> updateTask(
    TaskEntity task,
  ) async {
    try {
      final updated = TaskModel.fromEntity(task).copyWith(
        dueDate: task.dueDate?.toUtc(),
        clearDueDate: task.dueDate == null,
        isSynced: false,
        updatedAt: DateTime.now().toUtc(),
      );
      await _localDataSource.upsertTask(updated);
      return (failure: null, task: updated.toEntity());
    } on CacheException catch (e) {
      return (failure: CacheFailure(message: e.message), task: null);
    }
  }

  @override
  Future<({Failure? failure, TaskEntity? task})> toggleComplete(
    String id,
  ) async {
    try {
      final existing = await _localDataSource.getTaskById(id);
      if (existing == null || existing.isDeleted) {
        return (
          failure: const CacheFailure(message: 'Task not found.'),
          task: null,
        );
      }

      final updated = existing.copyWith(
        isCompleted: !existing.isCompleted,
        isSynced: false,
        updatedAt: DateTime.now().toUtc(),
      );
      await _localDataSource.upsertTask(updated);
      return (failure: null, task: updated.toEntity());
    } on CacheException catch (e) {
      return (failure: CacheFailure(message: e.message), task: null);
    }
  }

  @override
  Future<({Failure? failure})> deleteTask(String id) async {
    try {
      await _localDataSource.markSoftDeleted(id, DateTime.now().toUtc());
      return (failure: null);
    } on CacheException catch (e) {
      return (failure: CacheFailure(message: e.message));
    }
  }
}
