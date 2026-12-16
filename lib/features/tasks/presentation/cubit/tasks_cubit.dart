import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/sync/sync_service.dart';
import '../../domain/entities/task_entity.dart';
import '../../domain/repositories/task_repository.dart';
import 'tasks_state.dart';

/// Coordinates local-first task CRUD, filtering, and sync refreshes.
class TasksCubit extends Cubit<TasksState> {
  TasksCubit({
    required TaskRepository taskRepository,
    required SyncService syncService,
  })  : _taskRepository = taskRepository,
        _syncService = syncService,
        super(const TasksInitial()) {
    _syncSubscription = _syncService.onSyncCompleted.listen((_) {
      loadTasks(showLoading: false);
    });
  }

  final TaskRepository _taskRepository;
  final SyncService _syncService;
  StreamSubscription<void>? _syncSubscription;

  /// Loads active tasks from the local repository while preserving the active
  /// filter if already loaded.
  Future<void> loadTasks({bool showLoading = true}) async {
    final currentState = state;
    final activeFilter =
        currentState is TasksLoaded ? currentState.filter : TaskFilter.all;

    if (showLoading) {
      emit(const TasksLoading());
    }

    final result = await _taskRepository.getTasks();
    if (isClosed) return;

    final failure = result.failure;
    final tasks = result.tasks;
    if (failure != null || tasks == null) {
      emit(
        TasksError(
          message: failure?.message ?? 'Failed to load tasks.',
        ),
      );
      return;
    }

    emit(TasksLoaded(allTasks: tasks, filter: activeFilter));
  }

  /// Fetches a single task by [id], returning `null` if not found or on error.
  Future<TaskEntity?> getTaskById(String id) async {
    final result = await _taskRepository.getTaskById(id);
    return result.task;
  }

  /// Creates a new task locally, reloads the list, and triggers background sync.
  Future<bool> createTask({
    required String title,
    String? description,
    required TaskPriority priority,
    DateTime? dueDate,
  }) {
    return _runMutation(
      () async => (await _taskRepository.createTask(
        title: title,
        description: description,
        priority: priority,
        dueDate: dueDate,
      ))
          .failure,
    );
  }

  /// Updates an existing [task] locally, reloads the list, and triggers sync.
  Future<bool> updateTask(TaskEntity task) {
    return _runMutation(
      () async => (await _taskRepository.updateTask(task)).failure,
    );
  }

  /// Toggles completion status for task [id], reloads, and triggers sync.
  Future<void> toggleComplete(String id) async {
    await _runMutation(
      () async => (await _taskRepository.toggleComplete(id)).failure,
    );
  }

  /// Soft-deletes task [id] locally, reloads the list, and triggers sync.
  Future<bool> deleteTask(String id) {
    return _runMutation(
      () async => (await _taskRepository.deleteTask(id)).failure,
    );
  }

  /// Updates the active [TaskFilter] when tasks are loaded.
  void setFilter(TaskFilter filter) {
    if (state case final TasksLoaded loaded) {
      emit(loaded.copyWith(filter: filter));
    }
  }

  /// Clears any transient [TasksLoaded.actionErrorMessage].
  void clearActionError() {
    if (state case final TasksLoaded loaded) {
      if (loaded.actionErrorMessage != null) {
        emit(loaded.copyWith(clearActionError: true));
      }
    }
  }

  Future<bool> _runMutation(Future<Failure?> Function() mutation) async {
    final failure = await mutation();
    if (isClosed) return false;

    if (failure != null) {
      _emitMutationFailure(failure.message);
      return false;
    }

    await loadTasks(showLoading: false);
    if (isClosed) return true;
    unawaited(_syncService.syncAll());
    return true;
  }

  void _emitMutationFailure(String message) {
    if (state case final TasksLoaded loaded) {
      emit(loaded.copyWith(actionErrorMessage: message));
    } else {
      emit(TasksError(message: message));
    }
  }

  @override
  Future<void> close() async {
    await _syncSubscription?.cancel();
    return super.close();
  }
}
