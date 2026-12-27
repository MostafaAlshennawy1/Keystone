import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/time/clock.dart';
import '../../../tasks/domain/entities/task_entity.dart';
import '../../data/daily_plan_repository.dart';
import '../../domain/plan_generator.dart';
import 'daily_plan_state.dart';

class DailyPlanCubit extends Cubit<DailyPlanState> {
  DailyPlanCubit({
    required DailyPlanRepository repository,
    required Clock clock,
    void Function()? onLocalMutation,
  }) : _repository = repository,
       _clock = clock,
       _onLocalMutation = onLocalMutation,
       super(const DailyPlanInitial());

  final DailyPlanRepository _repository;
  final Clock _clock;
  void Function()? _onLocalMutation;

  /// Sets or clears the callback invoked after local daily plan mutations.
  void setOnLocalMutation(void Function()? cb) {
    _onLocalMutation = cb;
  }

  /// Formats [dt] as a local `YYYY-MM-DD` day key.
  static String formatDay(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static int computeCarriedOverCount(List<PlanSlotItem> slots) {
    return slots.where((s) => s.carriedFrom != null && !s.isDone).length;
  }

  Future<void> loadForToday(List<TaskEntity> tasks) async {
    final today = formatDay(_clock.now());
    emit(const DailyPlanLoading());

    try {
      final saved = await _repository.getPlanForDay(today);
      if (saved.isNotEmpty) {
        final ordered = _sorted(saved);
        emit(
          DailyPlanLoaded(
            day: today,
            slots: ordered,
            carriedOverCount: computeCarriedOverCount(ordered),
          ),
        );
        return;
      }

      final backlog = _toBacklog(tasks);
      final yesterday = await _repository.getPlanForDay(_previousDay(today));
      final hasYesterdayUnfinished = yesterday.any((item) => !item.isDone);

      if (backlog.isEmpty && !hasYesterdayUnfinished) {
        emit(
          DailyPlanLoaded(
            day: today,
            slots: const [],
            carriedOverCount: 0,
          ),
        );
        return;
      }

      final generated = await _repository.generateAndPersist(today, backlog);
      final ordered = _sorted(generated);
      emit(
        DailyPlanLoaded(
          day: today,
          slots: ordered,
          carriedOverCount: computeCarriedOverCount(ordered),
        ),
      );
      _onLocalMutation?.call();
    } catch (error) {
      emit(DailyPlanError('Failed to load daily plan: $error'));
    }
  }

  /// Reloads today's plan from persistence. When [allowGenerate] is `false`
  /// (e.g. immediately after a remote sync pull), no new plan is generated.
  Future<void> reloadForToday(
    List<TaskEntity> tasks, {
    bool allowGenerate = true,
  }) async {
    if (allowGenerate) {
      await loadForToday(tasks);
      return;
    }

    final today = formatDay(_clock.now());
    try {
      final saved = await _repository.getPlanForDay(today);
      final ordered = _sorted(saved);
      emit(
        DailyPlanLoaded(
          day: today,
          slots: ordered,
          carriedOverCount: computeCarriedOverCount(ordered),
        ),
      );
    } catch (error) {
      emit(DailyPlanError('Failed to load daily plan: $error'));
    }
  }

  Future<void> syncWithTasks(List<TaskEntity> tasks) async {
    final current = state;
    if (current is! DailyPlanLoaded) return;

    final taskById = <String, TaskEntity>{
      for (final task in tasks)
        if (!task.isDeleted) task.id: task,
    };

    var changed = false;
    final updated = <PlanSlotItem>[];
    for (final slot in current.slots) {
      final taskId = slot.taskId;
      final task = taskId == null ? null : taskById[taskId];
      if (task != null && task.isCompleted != slot.isDone) {
        changed = true;
        updated.add(
          PlanSlotItem(
            slotIndex: slot.slotIndex,
            taskId: slot.taskId,
            title: slot.title,
            problemKey: slot.problemKey,
            source: slot.source,
            carriedFrom: slot.carriedFrom,
            isDone: task.isCompleted,
          ),
        );
      } else {
        updated.add(slot);
      }
    }

    if (!changed) return;

    final ordered = _sorted(updated);
    try {
      await _repository.savePlan(current.day, ordered);
      emit(
        DailyPlanLoaded(
          day: current.day,
          slots: ordered,
          carriedOverCount: computeCarriedOverCount(ordered),
        ),
      );
    } catch (error) {
      emit(current.copyWith(errorMessage: 'Failed to sync plan: $error'));
    }
  }

  Future<void> assignTaskToSlot(int slotIndex, TaskEntity task) async {
    if (slotIndex < 0 || slotIndex >= PlanGenerator.maxSlots) return;

    final current = state;
    final day = current is DailyPlanLoaded
        ? current.day
        : formatDay(_clock.now());
    final existing = current is DailyPlanLoaded
        ? current.slots
        : await _repository.getPlanForDay(day);

    final updated = existing
        .where((s) => s.slotIndex != slotIndex && s.taskId != task.id)
        .toList();
    updated.add(
      PlanSlotItem(
        slotIndex: slotIndex,
        taskId: task.id,
        title: task.title,
        problemKey: null,
        source: PlanSlotItem.sourceManual,
        carriedFrom: null,
        isDone: task.isCompleted,
      ),
    );

    final ordered = _sorted(updated);
    try {
      await _repository.savePlan(day, ordered);
      emit(
        DailyPlanLoaded(
          day: day,
          slots: ordered,
          carriedOverCount: computeCarriedOverCount(ordered),
        ),
      );
      _onLocalMutation?.call();
    } catch (error) {
      if (current is DailyPlanLoaded) {
        emit(current.copyWith(errorMessage: 'Failed to assign slot: $error'));
      } else {
        emit(DailyPlanError('Failed to assign slot: $error'));
      }
    }
  }

  Future<void> clearSlot(int slotIndex) async {
    final current = state;
    if (current is! DailyPlanLoaded) return;

    final updated = current.slots
        .where((s) => s.slotIndex != slotIndex)
        .toList(growable: false);
    if (updated.length == current.slots.length) return;

    final ordered = _sorted(updated);
    try {
      await _repository.savePlan(current.day, ordered);
      emit(
        DailyPlanLoaded(
          day: current.day,
          slots: ordered,
          carriedOverCount: computeCarriedOverCount(ordered),
        ),
      );
      _onLocalMutation?.call();
    } catch (error) {
      emit(current.copyWith(errorMessage: 'Failed to clear slot: $error'));
    }
  }

  Future<void> toggleSlotDone(
    int slotIndex, {
    void Function(String taskId, bool isDone)? onTaskSync,
  }) async {
    final current = state;
    if (current is! DailyPlanLoaded) return;

    PlanSlotItem? toggled;
    final updated = <PlanSlotItem>[];
    for (final slot in current.slots) {
      if (slot.slotIndex == slotIndex) {
        toggled = PlanSlotItem(
          slotIndex: slot.slotIndex,
          taskId: slot.taskId,
          title: slot.title,
          problemKey: slot.problemKey,
          source: slot.source,
          carriedFrom: slot.carriedFrom,
          isDone: !slot.isDone,
        );
        updated.add(toggled);
      } else {
        updated.add(slot);
      }
    }

    if (toggled == null) return;

    final ordered = _sorted(updated);
    try {
      await _repository.savePlan(current.day, ordered);
      emit(
        DailyPlanLoaded(
          day: current.day,
          slots: ordered,
          carriedOverCount: computeCarriedOverCount(ordered),
        ),
      );
      _onLocalMutation?.call();
      if (toggled.taskId != null) {
        onTaskSync?.call(toggled.taskId!, toggled.isDone);
      }
    } catch (error) {
      emit(current.copyWith(errorMessage: 'Failed to update slot: $error'));
    }
  }

  /// Returns the first non-deleted, incomplete task in [tasks], or `null`.
  TaskEntity? nextIncompleteTask(List<TaskEntity> tasks) {
    for (final task in tasks) {
      if (!task.isDeleted && !task.isCompleted) {
        return task;
      }
    }
    return null;
  }

  /// Resets the daily plan state back to [DailyPlanInitial].
  void reset() {
    if (!isClosed) {
      emit(const DailyPlanInitial());
    }
  }

  static List<BacklogCandidate> _toBacklog(List<TaskEntity> tasks) {
    return [
      for (final task in tasks)
        if (!task.isDeleted && !task.isCompleted)
          (
            id: task.id,
            title: task.title,
            category: task.category.value,
            problemKey: null,
            priority: task.priority.value,
          ),
    ];
  }

  static List<PlanSlotItem> _sorted(List<PlanSlotItem> slots) {
    final copy = List<PlanSlotItem>.from(slots)
      ..sort((a, b) => a.slotIndex.compareTo(b.slotIndex));
    return List<PlanSlotItem>.unmodifiable(copy);
  }

  static String _previousDay(String day) {
    final parts = day.split('-');
    final dt = DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]) - 1,
    );
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
