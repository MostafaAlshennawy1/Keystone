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
  TaskRepositoryImpl({required TaskLocalDataSource localDataSource, Uuid? uuid})
    : _localDataSource = localDataSource,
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
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueDate,
    TaskCategory category = TaskCategory.general,
    TaskRecurrence recurrence = TaskRecurrence.none,
    List<SubTask> subtasks = const [],
    int? reminderMinutes,
    int? estimatedMinutes,
  }) async {
    try {
      final task = TaskModel(
        id: _uuid.v4(),
        title: title.trim(),
        description: description?.trim(),
        priority: priority,
        dueDate: dueDate?.toUtc(),
        isCompleted: false,
        isSynced: false,
        isDeleted: false,
        updatedAt: DateTime.now().toUtc(),
        category: category,
        recurrence: recurrence,
        subtasks: subtasks,
        reminderMinutes: reminderMinutes,
        estimatedMinutes: estimatedMinutes,
      );
      await _localDataSource.upsertTask(task);
      return (failure: null, task: task.toEntity());
    } on CacheException catch (e) {
      return (failure: CacheFailure(message: e.message), task: null);
    }
  }

  @override
  Future<({Failure? failure, List<TaskEntity>? tasks})> createTasks(
    List<TaskEntity> tasks,
  ) async {
    try {
      final now = DateTime.now().toUtc();
      final models = [
        for (final source in tasks)
          TaskModel(
            id: _uuid.v4(),
            title: source.title.trim(),
            description: source.description?.trim(),
            priority: source.priority,
            dueDate: source.dueDate?.toUtc(),
            isCompleted: false,
            isSynced: false,
            isDeleted: false,
            updatedAt: now,
            category: source.category,
            recurrence: source.recurrence,
            subtasks: source.subtasks,
            reminderMinutes: source.reminderMinutes,
          ),
      ];
      await _localDataSource.upsertTasks(models);
      return (
        failure: null,
        tasks: models.map((model) => model.toEntity()).toList(),
      );
    } on CacheException catch (e) {
      return (failure: CacheFailure(message: e.message), tasks: null);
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

      final now = DateTime.now().toUtc();
      final completing = !existing.isCompleted;
      final updated = existing.copyWith(
        isCompleted: completing,
        isSynced: false,
        updatedAt: now,
        completedAt: completing ? now : null,
        clearCompletedAt: !completing,
      );
      await _localDataSource.upsertTask(updated);

      if (completing && existing.recurrence != TaskRecurrence.none) {
        // Item 41: schedule from the later of dueDate and today so the next
        // occurrence is never born already overdue.
        // Item 41: derive today's midnight from local now (not UTC) so
        // late-night completions in non-UTC timezones never shift by a day.
        final nowLocal = now.toLocal();
        final todayLocal = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
        final dueLocal = existing.dueDate?.toLocal();
        final baseDate = (dueLocal != null && dueLocal.isAfter(todayLocal))
            ? dueLocal
            : DateTime(
                todayLocal.year,
                todayLocal.month,
                todayLocal.day,
                dueLocal?.hour ?? 0,
                dueLocal?.minute ?? 0,
              );
        final nextDate = _nextOccurrence(baseDate, existing.recurrence).toUtc();

        // Guard against duplicate open copies when toggling complete -> uncomplete -> complete.
        final currentTasks = await _localDataSource.getActiveTasks();
        final alreadyHasOpenCopy = currentTasks.any(
          (t) =>
              !t.isDeleted &&
              !t.isCompleted &&
              t.id != existing.id &&
              t.title == existing.title &&
              t.recurrence == existing.recurrence &&
              t.dueDate != null &&
              t.dueDate!.toUtc().year == nextDate.year &&
              t.dueDate!.toUtc().month == nextDate.month &&
              t.dueDate!.toUtc().day == nextDate.day,
        );
        if (!alreadyHasOpenCopy) {
          final nextTask = TaskModel(
            id: _uuid.v4(),
            title: existing.title,
            description: existing.description,
            priority: existing.priority,
            dueDate: nextDate,
            isCompleted: false,
            isSynced: false,
            isDeleted: false,
            updatedAt: now,
            category: existing.category,
            recurrence: existing.recurrence,
            subtasks: existing.subtasks
                .map((s) => s.copyWith(isCompleted: false))
                .toList(),
            reminderMinutes: existing.reminderMinutes,
          );
          await _localDataSource.upsertTask(nextTask);
        }
      }

      return (failure: null, task: updated.toEntity());
    } on CacheException catch (e) {
      return (failure: CacheFailure(message: e.message), task: null);
    }
  }

  DateTime _nextOccurrence(DateTime base, TaskRecurrence recurrence) {
    switch (recurrence) {
      case TaskRecurrence.daily:
        return DateTime(
          base.year,
          base.month,
          base.day + 1,
          base.hour,
          base.minute,
          base.second,
        );
      case TaskRecurrence.weekly:
        return DateTime(
          base.year,
          base.month,
          base.day + 7,
          base.hour,
          base.minute,
          base.second,
        );
      case TaskRecurrence.monthly:
        final nextMonth = base.month == 12 ? 1 : base.month + 1;
        final nextYear = base.month == 12 ? base.year + 1 : base.year;
        final lastDay = DateTime(nextYear, nextMonth + 1, 0).day;
        final clampedDay = base.day > lastDay ? lastDay : base.day;
        return DateTime(
          nextYear,
          nextMonth,
          clampedDay,
          base.hour,
          base.minute,
          base.second,
        );
      case TaskRecurrence.none:
        return base;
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
