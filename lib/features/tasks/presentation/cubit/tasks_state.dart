import 'package:equatable/equatable.dart';

import '../../domain/entities/task_entity.dart';

/// Filter options for displaying tasks in the task list.
enum TaskFilter { all, today, overdue, active, completed, highPriority }

/// Sort options for ordering displayed tasks.
enum TaskSort { smart, dueDate, priority, updatedAt }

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

/// Loaded state containing [allTasks], the active [filter], [sort],
/// optional [categoryFilter], and any transient [actionErrorMessage] from a
/// failed mutation.
// _derivedCache is a lazy memoization field, mutated only to fill the cache.
// ignore: must_be_immutable
final class TasksLoaded extends TasksState {
  TasksLoaded({
    required this.allTasks,
    this.filter = TaskFilter.all,
    this.sort = TaskSort.smart,
    this.categoryFilter,
    this.actionErrorMessage,
  });

  final List<TaskEntity> allTasks;
  final TaskFilter filter;
  final TaskSort sort;
  final TaskCategory? categoryFilter;
  final String? actionErrorMessage;

  // Derived data (filtered/visible lists, KPI counts, search index) is
  // computed once per state instance and cached, instead of re-filtering and
  // re-sorting on every getter access during build.
  _TasksDerived? _derivedCache;

  _TasksDerived get _derived => _derivedCache ??= _computeDerived();

  /// Tasks matching the currently selected [filter] and [categoryFilter].
  List<TaskEntity> get filteredTasks => _derived.filteredTasks;

  /// Tasks matching [filter] ordered by the active [sort].
  List<TaskEntity> get visibleTasks => _derived.visibleTasks;

  int get activeCount => _derived.activeCount;
  int get completedCount => _derived.completedCount;
  int get pendingCount => _derived.pendingCount;
  int get overdueCount => _derived.overdueCount;

  /// [visibleTasks] narrowed by a free-text [query] (normalized here), using
  /// the precomputed lowercase search index — no per-keystroke allocations.
  List<TaskEntity> searchVisible(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return visibleTasks;
    final index = _derived.searchIndex;
    return [
      for (final task in visibleTasks)
        if ((index[task.id] ?? _searchTextFor(task)).contains(normalized)) task,
    ];
  }

  static String _searchTextFor(TaskEntity task) =>
      '${task.title.toLowerCase()}\n${task.description?.toLowerCase() ?? ''}';

  _TasksDerived _computeDerived() {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);

    var active = 0;
    var completed = 0;
    var pending = 0;
    var overdue = 0;
    final searchIndex = <String, String>{};
    for (final task in allTasks) {
      if (task.isCompleted) {
        completed++;
      } else {
        active++;
        final due = task.dueDate;
        if (due != null) {
          final localDue = due.toLocal();
          final dueDay = DateTime(localDue.year, localDue.month, localDue.day);
          if (dueDay.isBefore(todayStart)) overdue++;
        }
      }
      if (!task.isSynced) pending++;
      searchIndex[task.id] = _searchTextFor(task);
    }

    final byFilter = switch (filter) {
      TaskFilter.all => allTasks,
      TaskFilter.today => allTasks.where((t) {
        if (t.isDeleted || t.dueDate == null) return false;
        final localDue = t.dueDate!.toLocal();
        return localDue.year == now.year &&
            localDue.month == now.month &&
            localDue.day == now.day;
      }).toList(),
      TaskFilter.overdue => allTasks.where((t) {
        if (t.isDeleted || t.isCompleted || t.dueDate == null) return false;
        final localDue = t.dueDate!.toLocal();
        final dueDay = DateTime(localDue.year, localDue.month, localDue.day);
        return dueDay.isBefore(todayStart);
      }).toList(),
      TaskFilter.active => allTasks.where((t) => !t.isCompleted).toList(),
      TaskFilter.completed => allTasks.where((t) => t.isCompleted).toList(),
      TaskFilter.highPriority =>
        allTasks.where((t) => t.priority == TaskPriority.high).toList(),
    };

    final activeCategory = categoryFilter;
    final filtered = activeCategory == null
        ? byFilter
        : byFilter.where((t) => t.category == activeCategory).toList();

    return _TasksDerived(
      filteredTasks: filtered,
      visibleTasks: _sortTasks(List<TaskEntity>.of(filtered)),
      activeCount: active,
      completedCount: completed,
      pendingCount: pending,
      overdueCount: overdue,
      searchIndex: searchIndex,
    );
  }

  List<TaskEntity> _sortTasks(List<TaskEntity> list) {
    list.sort((a, b) {
      switch (sort) {
        case TaskSort.smart:
          if (a.isCompleted != b.isCompleted) {
            return a.isCompleted ? 1 : -1;
          }
          final dueCompare = _compareNullableDueDates(a.dueDate, b.dueDate);
          if (dueCompare != 0) return dueCompare;
          final prioCompare = b.priority.value.compareTo(a.priority.value);
          if (prioCompare != 0) return prioCompare;
          return b.updatedAt.compareTo(a.updatedAt);
        case TaskSort.dueDate:
          final dueCompare = _compareNullableDueDates(a.dueDate, b.dueDate);
          if (dueCompare != 0) return dueCompare;
          final prioCompare = b.priority.value.compareTo(a.priority.value);
          if (prioCompare != 0) return prioCompare;
          return b.updatedAt.compareTo(a.updatedAt);
        case TaskSort.priority:
          final prioCompare = b.priority.value.compareTo(a.priority.value);
          if (prioCompare != 0) return prioCompare;
          if (a.isCompleted != b.isCompleted) {
            return a.isCompleted ? 1 : -1;
          }
          final dueCompare = _compareNullableDueDates(a.dueDate, b.dueDate);
          if (dueCompare != 0) return dueCompare;
          return b.updatedAt.compareTo(a.updatedAt);
        case TaskSort.updatedAt:
          return b.updatedAt.compareTo(a.updatedAt);
      }
    });
    return list;
  }

  static int _compareNullableDueDates(DateTime? a, DateTime? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return a.compareTo(b);
  }

  TasksLoaded copyWith({
    List<TaskEntity>? allTasks,
    TaskFilter? filter,
    TaskSort? sort,
    TaskCategory? categoryFilter,
    bool clearCategoryFilter = false,
    String? actionErrorMessage,
    bool clearActionError = false,
  }) {
    return TasksLoaded(
      allTasks: allTasks ?? this.allTasks,
      filter: filter ?? this.filter,
      sort: sort ?? this.sort,
      categoryFilter: clearCategoryFilter
          ? null
          : (categoryFilter ?? this.categoryFilter),
      actionErrorMessage: clearActionError
          ? null
          : (actionErrorMessage ?? this.actionErrorMessage),
    );
  }

  @override
  List<Object?> get props => [
    allTasks,
    filter,
    sort,
    categoryFilter,
    actionErrorMessage,
  ];
}

/// Cached derived data for one [TasksLoaded] instance (see [_derivedCache]).
class _TasksDerived {
  const _TasksDerived({
    required this.filteredTasks,
    required this.visibleTasks,
    required this.activeCount,
    required this.completedCount,
    required this.pendingCount,
    required this.overdueCount,
    required this.searchIndex,
  });

  final List<TaskEntity> filteredTasks;
  final List<TaskEntity> visibleTasks;
  final int activeCount;
  final int completedCount;
  final int pendingCount;
  final int overdueCount;
  final Map<String, String> searchIndex;
}

/// Error state when loading or mutating tasks fails outside a loaded state.
final class TasksError extends TasksState {
  const TasksError({required this.message});

  final String message;

  @override
  List<Object?> get props => [message];
}
