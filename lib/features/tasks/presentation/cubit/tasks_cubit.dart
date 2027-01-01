import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/database/local_database.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/services/home_widget_service.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/sync/sync_service.dart';
import '../../data/task_order_store.dart';
import '../../domain/entities/task_entity.dart';
import '../../domain/repositories/task_repository.dart';
import 'tasks_state.dart';

/// Coordinates local-first task CRUD, filtering, and sync refreshes.
class TasksCubit extends Cubit<TasksState> {
  TasksCubit({
    required TaskRepository taskRepository,
    required SyncService syncService,
    NotificationService? notificationService,
    HomeWidgetService? homeWidgetService,
    TaskOrderStore? taskOrderStore,
    LocalDatabase? localDatabase,
  }) : _taskRepository = taskRepository,
       _syncService = syncService,
       _notificationService = notificationService,
       _homeWidgetService = homeWidgetService,
       _localDatabase = localDatabase,
       _taskOrderStore =
           taskOrderStore ??
           (localDatabase != null ? TaskOrderStore(localDatabase) : null),
       super(const TasksInitial()) {
    _syncSubscription = _syncService.onSyncCompleted.listen((event) {
      if (event.hasRemoteChanges) {
        loadTasks(showLoading: false);
        return;
      }
      if (event.syncedTaskVersions.isEmpty) return;

      final current = state;
      if (current is! TasksLoaded) return;
      final patched = <TaskEntity>[];
      var changed = false;
      for (final task in current.allTasks) {
        final pushedAt = event.syncedTaskVersions[task.id];
        if (!task.isSynced &&
            pushedAt != null &&
            pushedAt.isAtSameMomentAs(task.updatedAt)) {
          patched.add(task.copyWith(isSynced: true));
          changed = true;
        } else {
          patched.add(task);
        }
      }
      if (changed) emit(current.copyWith(allTasks: patched));
    });
  }

  final TaskRepository _taskRepository;
  final SyncService _syncService;
  final NotificationService? _notificationService;
  final HomeWidgetService? _homeWidgetService;
  final LocalDatabase? _localDatabase;
  final TaskOrderStore? _taskOrderStore;
  StreamSubscription<SyncCompletionEvent>? _syncSubscription;

  void _refreshHomeWidget() {
    final service = _homeWidgetService;
    if (service != null) {
      unawaited(service.updateWidget());
    }
  }

  /// Loads active tasks from the local repository while preserving the active
  /// filter, sort order, and category filter if already loaded.
  Future<void> loadTasks({bool showLoading = true}) async {
    final currentState = state;
    final activeFilter = currentState is TasksLoaded
        ? currentState.filter
        : TaskFilter.all;
    final activeSort = currentState is TasksLoaded
        ? currentState.sort
        : TaskSort.smart;
    final activeCategoryFilter = currentState is TasksLoaded
        ? currentState.categoryFilter
        : null;

    if (showLoading) {
      emit(const TasksLoading());
    }

    final result = await _taskRepository.getTasks();
    if (isClosed) return;

    final failure = result.failure;
    final tasks = result.tasks;
    if (failure != null || tasks == null) {
      emit(TasksError(message: failure?.message ?? 'Failed to load tasks.'));
      return;
    }

    emit(
      TasksLoaded(
        allTasks: tasks,
        filter: activeFilter,
        sort: activeSort,
        categoryFilter: activeCategoryFilter,
      ),
    );
    _refreshHomeWidget();
  }

  /// Fetches a single task by [id], returning `null` if not found or on error.
  Future<TaskEntity?> getTaskById(String id) async {
    final result = await _taskRepository.getTaskById(id);
    return result.task;
  }

  /// Creates a new task locally, updates the in-memory list, and triggers
  /// a debounced background sync.
  Future<bool> createTask({
    required String title,
    String? description,
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueDate,
    TaskCategory category = TaskCategory.general,
    TaskRecurrence recurrence = TaskRecurrence.none,
    List<SubTask> subtasks = const [],
    int? reminderMinutes,
    int? estimatedMinutes,
  }) {
    TaskEntity? created;
    return _runMutation(
      () async {
        final result = await _taskRepository.createTask(
          title: title,
          description: description,
          priority: priority,
          dueDate: dueDate,
          category: category,
          recurrence: recurrence,
          subtasks: subtasks,
          reminderMinutes: reminderMinutes,
          estimatedMinutes: estimatedMinutes,
        );
        created = result.task;
        if (created != null) {
          await _notificationService?.scheduleTaskReminder(created!);
        }
        return result.failure;
      },
      applySuccess: (loaded) => created == null
          ? loaded
          : loaded.copyWith(allTasks: [...loaded.allTasks, created!]),
    );
  }

  /// Updates an existing [task] locally, patches the in-memory list, and
  /// triggers a debounced sync.
  Future<bool> updateTask(TaskEntity task) {
    TaskEntity? updated;
    return _runMutation(
      () async {
        final result = await _taskRepository.updateTask(task);
        updated = result.task;
        if (updated != null) {
          await _notificationService?.scheduleTaskReminder(updated!);
        }
        return result.failure;
      },
      applySuccess: (loaded) => updated == null
          ? loaded
          : loaded.copyWith(allTasks: _upsert(loaded.allTasks, updated!)),
    );
  }

  static List<TaskEntity> _upsert(List<TaskEntity> tasks, TaskEntity task) {
    final index = tasks.indexWhere((t) => t.id == task.id);
    if (index < 0) return [...tasks, task];
    final next = [...tasks];
    next[index] = task;
    return next;
  }

  /// Toggles completion status for task [id], patches the in-memory list,
  /// and triggers a debounced sync. Completing a recurring task spawns the
  /// next occurrence in the repository, so that case reloads from the
  /// repository instead of patching in place.
  Future<void> toggleComplete(String id) async {
    TaskEntity? updated;
    final current = state;
    final spawnsRecurrence =
        current is TasksLoaded &&
        current.allTasks.any(
          (t) =>
              t.id == id &&
              !t.isCompleted &&
              t.recurrence != TaskRecurrence.none,
        );
    final previousIds = spawnsRecurrence
        ? current.allTasks.map((t) => t.id).toSet()
        : const <String>{};
    await _runMutation(
      () async {
        final result = await _taskRepository.toggleComplete(id);
        updated = result.task;
        if (updated != null) {
          if (updated!.isCompleted) {
            await _notificationService?.cancelTaskReminder(id);
          } else {
            await _notificationService?.scheduleTaskReminder(updated!);
          }
        }
        return result.failure;
      },
      applySuccess: spawnsRecurrence
          ? null
          : (loaded) => updated == null
                ? loaded
                : loaded.copyWith(allTasks: _upsert(loaded.allTasks, updated!)),
    );
    if (spawnsRecurrence && !isClosed) {
      final after = state;
      if (after is TasksLoaded) {
        final sourceTags = await _localDatabase?.getSetting('task.tags.$id');
        for (final task in after.allTasks) {
          if (!previousIds.contains(task.id) && !task.isCompleted) {
            // Item 42: copy tags onto the next repeating occurrence.
            if (sourceTags != null && sourceTags.isNotEmpty) {
              try {
                await _localDatabase?.setSetting(
                  'task.tags.${task.id}',
                  sourceTags,
                );
              } catch (_) {}
            }
            if (_notificationService != null && task.reminderMinutes != null) {
              await _notificationService.scheduleTaskReminder(task);
            }
          }
        }
      }
    }
  }

  /// Reschedules task [id] to [newDueDate], or clears both `dueDate` and
  /// `reminderMinutes` when [newDueDate] is `null`, without opening the full
  /// edit form.
  Future<bool> rescheduleTask(String id, DateTime? newDueDate) async {
    TaskEntity? existing;
    final current = state;
    if (current is TasksLoaded) {
      for (final task in current.allTasks) {
        if (task.id == id) {
          existing = task;
          break;
        }
      }
    }
    existing ??= await getTaskById(id);
    if (existing == null || isClosed) return false;

    final updated = newDueDate == null
        ? existing.copyWith(clearDueDate: true, clearReminderMinutes: true)
        : existing.copyWith(dueDate: newDueDate);
    return updateTask(updated);
  }

  /// Toggles a single [SubTask] inside [task] and persists the update.
  Future<void> toggleSubtask(TaskEntity task, String subtaskId) async {
    final updatedSubtasks = task.subtasks
        .map(
          (s) =>
              s.id == subtaskId ? s.copyWith(isCompleted: !s.isCompleted) : s,
        )
        .toList();
    await updateTask(task.copyWith(subtasks: updatedSubtasks));
  }

  /// Replaces the subtasks of [task] with [subtasks] and persists the update.
  Future<bool> updateSubtasks(TaskEntity task, List<SubTask> subtasks) {
    return updateTask(task.copyWith(subtasks: subtasks));
  }

  /// Promotes [sub] out of [parent] into a standalone top-level task.
  Future<bool> promoteSubtaskToTask(TaskEntity parent, SubTask sub) async {
    final created = await createTask(
      title: sub.title,
      priority: parent.priority,
      dueDate: parent.dueDate,
      category: parent.category,
    );
    if (!created || isClosed) return false;
    final remaining = parent.subtasks
        .where((item) => item.id != sub.id)
        .toList();
    return updateSubtasks(parent, remaining);
  }

  /// Persists a manual task ordering and reorders the loaded in-memory list.
  Future<void> reorderTaskOrder(List<String> orderedIds) async {
    final store = _taskOrderStore;
    if (store != null) {
      await store.save(orderedIds);
    }
    final current = state;
    if (current is TasksLoaded && !isClosed) {
      final reordered = store != null
          ? store.apply(current.allTasks, orderedIds)
          : TaskOrderStore.applyOrder(current.allTasks, orderedIds);
      emit(current.copyWith(allTasks: reordered));
      _refreshHomeWidget();
    }
  }

  /// Imports a list of [tasks] (e.g., from JSON backup) in one batch write
  /// and merges the created tasks into the in-memory list.
  Future<int> importTasks(List<TaskEntity> tasks) async {
    if (tasks.isEmpty) return 0;
    final result = await _taskRepository.createTasks(tasks);
    final created = result.tasks ?? const <TaskEntity>[];
    for (final task in created) {
      await _notificationService?.scheduleTaskReminder(task);
    }
    if (isClosed || created.isEmpty) return created.length;

    final current = state;
    if (current is TasksLoaded) {
      emit(current.copyWith(allTasks: [...current.allTasks, ...created]));
      _refreshHomeWidget();
    } else {
      await loadTasks(showLoading: false);
      if (isClosed) return created.length;
    }
    _syncService.scheduleSync();
    return created.length;
  }

  /// Soft-deletes task [id] locally, removes it from the in-memory list, and
  /// triggers a debounced sync.
  Future<bool> deleteTask(String id) {
    return _runMutation(
      () async {
        final result = await _taskRepository.deleteTask(id);
        if (result.failure == null) {
          await _notificationService?.cancelTaskReminder(id);
        }
        return result.failure;
      },
      applySuccess: (loaded) => loaded.copyWith(
        allTasks: loaded.allTasks.where((t) => t.id != id).toList(),
      ),
    );
  }

  /// Restores a previously soft-deleted [task], merges it back into the
  /// in-memory list, and triggers a debounced sync.
  Future<bool> restoreTask(TaskEntity task) {
    TaskEntity? restored;
    return _runMutation(
      () async {
        final result = await _taskRepository.updateTask(
          task.copyWith(isDeleted: false),
        );
        restored = result.task;
        if (restored != null) {
          await _notificationService?.scheduleTaskReminder(restored!);
        }
        return result.failure;
      },
      applySuccess: (loaded) => restored == null
          ? loaded
          : loaded.copyWith(allTasks: _upsert(loaded.allTasks, restored!)),
    );
  }

  /// Updates the active [TaskFilter] when tasks are loaded.
  void setFilter(TaskFilter filter) {
    if (state case final TasksLoaded loaded) {
      emit(loaded.copyWith(filter: filter));
    }
  }

  /// Updates the active [TaskSort] when tasks are loaded.
  void setSort(TaskSort sort) {
    if (state case final TasksLoaded loaded) {
      emit(loaded.copyWith(sort: sort));
    }
  }

  /// Updates the active [TaskCategory] filter when tasks are loaded.
  void setCategoryFilter(TaskCategory? category) {
    if (state case final TasksLoaded loaded) {
      if (category == null) {
        emit(loaded.copyWith(clearCategoryFilter: true));
      } else {
        emit(loaded.copyWith(categoryFilter: category));
      }
    }
  }

  /// Resets tasks state back to [TasksInitial] (e.g., on user sign-out).
  void reset() {
    emit(const TasksInitial());
    _refreshHomeWidget();
  }

  /// Clears any transient [TasksLoaded.actionErrorMessage].
  void clearActionError() {
    if (state case final TasksLoaded loaded) {
      if (loaded.actionErrorMessage != null) {
        emit(loaded.copyWith(clearActionError: true));
      }
    }
  }

  /// Runs [mutation] against the repository, then patches the in-memory
  /// list via [applySuccess] (falling back to a reload when no patch is
  /// supplied or the cubit is not in a loaded state) and schedules a
  /// debounced sync.
  Future<bool> _runMutation(
    Future<Failure?> Function() mutation, {
    TasksLoaded Function(TasksLoaded loaded)? applySuccess,
  }) async {
    final failure = await mutation();
    if (isClosed) return false;

    if (failure != null) {
      _emitMutationFailure(failure.message);
      return false;
    }

    final current = state;
    if (applySuccess != null && current is TasksLoaded) {
      emit(applySuccess(current));
      _refreshHomeWidget();
    } else {
      await loadTasks(showLoading: false);
      if (isClosed) return true;
    }
    _syncService.scheduleSync();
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
