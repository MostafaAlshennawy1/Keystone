import '../../../../core/errors/failures.dart';
import '../entities/task_entity.dart';

/// Contract for local-first task operations.
abstract interface class TaskRepository {
  Future<({Failure? failure, List<TaskEntity>? tasks})> getTasks();

  Future<({Failure? failure, TaskEntity? task})> getTaskById(String id);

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
  });

  /// Creates many tasks (e.g. JSON import) with fresh ids in one batch write.
  Future<({Failure? failure, List<TaskEntity>? tasks})> createTasks(
    List<TaskEntity> tasks,
  );

  Future<({Failure? failure, TaskEntity? task})> updateTask(TaskEntity task);

  Future<({Failure? failure, TaskEntity? task})> toggleComplete(String id);

  Future<({Failure? failure})> deleteTask(String id);
}
