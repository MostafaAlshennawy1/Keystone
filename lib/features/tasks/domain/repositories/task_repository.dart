import '../../../../core/errors/failures.dart';
import '../entities/task_entity.dart';

/// Contract for local-first task operations.
abstract interface class TaskRepository {
  Future<({Failure? failure, List<TaskEntity>? tasks})> getTasks();

  Future<({Failure? failure, TaskEntity? task})> getTaskById(String id);

  Future<({Failure? failure, TaskEntity? task})> createTask({
    required String title,
    String? description,
    required TaskPriority priority,
    DateTime? dueDate,
  });

  Future<({Failure? failure, TaskEntity? task})> updateTask(TaskEntity task);

  Future<({Failure? failure, TaskEntity? task})> toggleComplete(String id);

  Future<({Failure? failure})> deleteTask(String id);
}
