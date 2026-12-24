import 'entities/task_entity.dart';
import 'task_due_time.dart';

/// Builds a canonical local minute bucket key (`YYYY-MM-DD HH:MM`) for [dt].
String minuteKeyFor(DateTime dt) {
  final local = dt.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm';
}

/// Returns `true` when [a] and [b] fall on the same local calendar day.
bool isSameLocalDay(DateTime a, DateTime b) {
  final la = a.toLocal();
  final lb = b.toLocal();
  return la.year == lb.year && la.month == lb.month && la.day == lb.day;
}

/// Groups active (non-deleted, non-completed) tasks that have an explicit local
/// time (`hasExplicitTime(task.dueDate)`) by `YYYY-MM-DD HH:MM`.
///
/// Only buckets containing 2 or more tasks are returned.
Map<String, List<TaskEntity>> findTimeConflicts(List<TaskEntity> tasks) {
  final buckets = <String, List<TaskEntity>>{};
  for (final task in tasks) {
    if (task.isDeleted || task.isCompleted) continue;
    final due = task.dueDate;
    if (!hasExplicitTime(due)) continue;
    final key = minuteKeyFor(due!);
    (buckets[key] ??= <TaskEntity>[]).add(task);
  }
  buckets.removeWhere((_, list) => list.length < 2);
  return buckets;
}

/// Returns non-deleted tasks due on local [day] or completed on local [day].
///
/// Timed tasks appear first, sorted chronologically (`dueDate` ascending, then
/// priority desc, then `updatedAt` desc). Untimed tasks follow, sorted by their
/// index in [manualOrderIds] when present, then priority desc, then `updatedAt`
/// desc.
List<TaskEntity> tasksForDayOrdered(
  List<TaskEntity> tasks,
  DateTime day, {
  List<String> manualOrderIds = const [],
}) {
  final manualIndex = <String, int>{
    for (var i = 0; i < manualOrderIds.length; i++) manualOrderIds[i]: i,
  };

  final timed = <TaskEntity>[];
  final untimed = <TaskEntity>[];

  for (final task in tasks) {
    if (task.isDeleted) continue;
    final due = task.dueDate;
    final dueOnDay = due != null && isSameLocalDay(due, day);
    final completedOnDay = task.isCompleted &&
        task.completedAt != null &&
        isSameLocalDay(task.completedAt!, day);
    if (!dueOnDay && !completedOnDay) continue;

    if (dueOnDay && hasExplicitTime(due)) {
      timed.add(task);
    } else {
      untimed.add(task);
    }
  }

  timed.sort((a, b) {
    final cmp = a.dueDate!.toLocal().compareTo(b.dueDate!.toLocal());
    if (cmp != 0) return cmp;
    final priorityCmp = b.priority.value.compareTo(a.priority.value);
    if (priorityCmp != 0) return priorityCmp;
    return b.updatedAt.compareTo(a.updatedAt);
  });

  untimed.sort((a, b) {
    final idxA = manualIndex[a.id];
    final idxB = manualIndex[b.id];
    if (idxA != null && idxB != null) return idxA.compareTo(idxB);
    if (idxA != null) return -1;
    if (idxB != null) return 1;
    final priorityCmp = b.priority.value.compareTo(a.priority.value);
    if (priorityCmp != 0) return priorityCmp;
    return b.updatedAt.compareTo(a.updatedAt);
  });

  return [...timed, ...untimed];
}

/// Advances [task]'s local `dueDate` in 30-minute increments until its minute
/// key does not appear in [occupiedMinuteKeys].
DateTime suggestConflictFix(
  TaskEntity task,
  Set<String> occupiedMinuteKeys,
) {
  var candidate = (task.dueDate ?? DateTime.now()).toLocal();
  do {
    candidate = candidate.add(const Duration(minutes: 30));
  } while (occupiedMinuteKeys.contains(minuteKeyFor(candidate)));
  return candidate;
}
