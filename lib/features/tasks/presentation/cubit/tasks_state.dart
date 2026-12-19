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

  // Seeds reused from a previous state when patching tasks, so unchanged
  // tasks do not have their search text rebuilt from scratch.
  Map<String, String>? _searchIndexSeed;
  Map<String, TaskEntity>? _taskSeedById;

  // Last search result cache (query -> list) for repeated builds.
  String? _lastSearchQuery;
  List<TaskEntity>? _lastSearchResult;
  _TasksDerived? _lastDerivedForSearch;

  _TasksDerived get _derived => _derivedCache ??= _computeDerived();

  /// Tasks matching the currently selected [filter] and [categoryFilter].
  List<TaskEntity> get filteredTasks => _derived.filteredTasks;

  /// Tasks matching [filter] ordered by the active [sort].
  List<TaskEntity> get visibleTasks => _derived.visibleTasks;

  int get activeCount => _derived.activeCount;
  int get completedCount => _derived.completedCount;
  int get pendingCount => _derived.pendingCount;
  int get overdueCount => _derived.overdueCount;

  /// O(1) task lookup by id for detail pages and row-level selectors.
  Map<String, TaskEntity> get tasksById => _derived.tasksById;

  TaskEntity? taskById(String id) => _derived.tasksById[id];

  /// [visibleTasks] narrowed by a free-text [query] (normalized here), using
  /// the precomputed lowercase search index — no per-keystroke allocations.
  List<TaskEntity> searchVisible(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return visibleTasks;
    if (_lastDerivedForSearch == _derivedCache &&
        _lastSearchQuery == normalized &&
        _lastSearchResult != null) {
      return _lastSearchResult!;
    }
    final index = _derived.searchIndex;
    final result = [
      for (final task in visibleTasks)
        if ((index[task.id] ?? _searchTextFor(task)).contains(normalized)) task,
    ];
    _lastDerivedForSearch = _derivedCache;
    _lastSearchQuery = normalized;
    _lastSearchResult = result;
    return result;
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
    final tasksById = <String, TaskEntity>{};
    for (final task in allTasks) {
      tasksById[task.id] = task;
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
      final cached = _searchIndexSeed?[task.id];
      final previous = _taskSeedById?[task.id];
      searchIndex[task.id] =
          cached != null &&
              previous != null &&
              previous.title == task.title &&
              previous.description == task.description
          ? cached
          : _searchTextFor(task);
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
      tasksById: tasksById,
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
    final next = TasksLoaded(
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
    if (allTasks != null && _derivedCache != null) {
      next._searchIndexSeed = _derivedCache!.searchIndex;
      next._taskSeedById = _derivedCache!.tasksById;
    }
    return next;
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
    required this.tasksById,
  });

  final List<TaskEntity> filteredTasks;
  final List<TaskEntity> visibleTasks;
  final int activeCount;
  final int completedCount;
  final int pendingCount;
  final int overdueCount;
  final Map<String, String> searchIndex;
  final Map<String, TaskEntity> tasksById;
}

/// Error state when loading or mutating tasks fails outside a loaded state.
final class TasksError extends TasksState {
  const TasksError({required this.message});

  final String message;

  @override
  List<Object?> get props => [message];
}
