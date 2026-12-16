import 'package:equatable/equatable.dart';

import '../../domain/entities/task_entity.dart';

/// Filter options for displaying tasks in the task list.
enum TaskFilter { all, active, completed, highPriority }

/// Base state for [TasksCubit].
sealed class TasksState extends Equatable {
  const TasksState();

  @override
  List<Object?> get props => const [];
}

/// Initial state before tasks have been loaded.
final class TasksInitial extends TasksState {
  const TasksInitial();
}

/// Loading state while fetching tasks from the local repository.
final class TasksLoading extends TasksState {
  const TasksLoading();
}

/// Loaded state containing [allTasks], the active [filter], and any transient
/// [actionErrorMessage] from a failed mutation.
final class TasksLoaded extends TasksState {
  const TasksLoaded({
    required this.allTasks,
    this.filter = TaskFilter.all,
    this.actionErrorMessage,
  });

  final List<TaskEntity> allTasks;
  final TaskFilter filter;
  final String? actionErrorMessage;

  /// Tasks matching the currently selected [filter].
  List<TaskEntity> get filteredTasks => switch (filter) {
        TaskFilter.all => allTasks,
        TaskFilter.active => allTasks.where((t) => !t.isCompleted).toList(),
        TaskFilter.completed => allTasks.where((t) => t.isCompleted).toList(),
        TaskFilter.highPriority =>
          allTasks.where((t) => t.priority == TaskPriority.high).toList(),
      };

  TasksLoaded copyWith({
    List<TaskEntity>? allTasks,
    TaskFilter? filter,
    String? actionErrorMessage,
    bool clearActionError = false,
  }) {
    return TasksLoaded(
      allTasks: allTasks ?? this.allTasks,
      filter: filter ?? this.filter,
      actionErrorMessage: clearActionError
          ? null
          : (actionErrorMessage ?? this.actionErrorMessage),
    );
  }

  @override
  List<Object?> get props => [allTasks, filter, actionErrorMessage];
}

/// Error state when loading or mutating tasks fails outside a loaded state.
final class TasksError extends TasksState {
  const TasksError({required this.message});

  final String message;

  @override
  List<Object?> get props => [message];
}
