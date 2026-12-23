import 'package:equatable/equatable.dart';

/// A single slot (`0..2`) in the user's daily plan.
class PlanSlotItem extends Equatable {
  const PlanSlotItem({
    required this.slotIndex,
    this.taskId,
    required this.title,
    this.problemKey,
    this.source = sourceAuto,
    this.carriedFrom,
    this.isDone = false,
  });

  static const String sourceAuto = 'auto';
  static const String sourceAssistant = 'assistant';
  static const String sourceManual = 'manual';

  final int slotIndex;
  final String? taskId;
  final String title;
  final String? problemKey;
  final String source;
  final String? carriedFrom;
  final bool isDone;

  bool get isLocked => source == sourceAssistant || source == sourceManual;

  @override
  List<Object?> get props => [
    slotIndex,
    taskId,
    title,
    problemKey,
    source,
    carriedFrom,
    isDone,
  ];
}

typedef BacklogCandidate = ({
  String id,
  String title,
  String category,
  String? problemKey,
  int priority,
});

/// Pure deterministic generator for Keystone's 3-slot daily plan.
abstract final class PlanGenerator {
  static const int maxSlots = 3;
  static const int maxCarryOvers = 2;

  /// Builds up to 3 plan slots for [today] without overwriting locked
  /// (`assistant` or `manual`) slots already present in [existingToday].
  static List<PlanSlotItem> generate({
    required String today,
    required List<PlanSlotItem> existingToday,
    required List<PlanSlotItem> yesterdayUnfinished,
    required List<BacklogCandidate> backlog,
  }) {
    final slots = <int, PlanSlotItem>{};
    final usedTaskIds = <String>{};
    final usedProblemKeys = <String>{};

    // Preserve all assistant/manual slots in place.
    for (final item in existingToday) {
      if (item.slotIndex < 0 || item.slotIndex >= maxSlots) continue;
      if (!item.isLocked) continue;
      slots[item.slotIndex] = item;
      if (item.taskId != null) usedTaskIds.add(item.taskId!);
      if (item.problemKey != null) usedProblemKeys.add(item.problemKey!);
    }

    final openSlots = <int>[
      for (var i = 0; i < maxSlots; i++)
        if (!slots.containsKey(i)) i,
    ];
    if (openSlots.isEmpty) {
      return _orderedSlots(slots);
    }

    var cursor = 0;
    final yesterdayKey = _previousDay(today);

    // 1. Carry over up to 2 unfinished items from yesterday.
    final sortedCarryOvers = yesterdayUnfinished
        .where((item) => !item.isDone)
        .toList()
      ..sort((a, b) => a.slotIndex.compareTo(b.slotIndex));

    var carriedCount = 0;
    for (final item in sortedCarryOvers) {
      if (cursor >= openSlots.length || carriedCount >= maxCarryOvers) break;
      if (_isDuplicate(item.taskId, item.problemKey, usedTaskIds, usedProblemKeys)) {
        continue;
      }

      final slotIndex = openSlots[cursor++];
      slots[slotIndex] = PlanSlotItem(
        slotIndex: slotIndex,
        taskId: item.taskId,
        title: item.title,
        problemKey: item.problemKey,
        source: PlanSlotItem.sourceAuto,
        carriedFrom: item.carriedFrom ?? yesterdayKey,
        isDone: false,
      );
      if (item.taskId != null) usedTaskIds.add(item.taskId!);
      if (item.problemKey != null) usedProblemKeys.add(item.problemKey!);
      carriedCount++;
    }

    // 2. Nearest study/urgent task from backlog.
    if (cursor < openSlots.length) {
      final studyOrUrgent = _pickBest(
        backlog,
        usedTaskIds: usedTaskIds,
        usedProblemKeys: usedProblemKeys,
        predicate: (c) {
          final cat = c.category.trim().toLowerCase();
          return cat == 'study' || cat == 'urgent';
        },
      );
      if (studyOrUrgent != null) {
        final slotIndex = openSlots[cursor++];
        slots[slotIndex] = _fromBacklog(slotIndex, studyOrUrgent);
        usedTaskIds.add(studyOrUrgent.id);
        if (studyOrUrgent.problemKey != null) {
          usedProblemKeys.add(studyOrUrgent.problemKey!);
        }
      }
    }

    // 3. Problem-key task from backlog.
    if (cursor < openSlots.length) {
      final problemTask = _pickBest(
        backlog,
        usedTaskIds: usedTaskIds,
        usedProblemKeys: usedProblemKeys,
        predicate: (c) =>
            c.problemKey != null && c.problemKey!.trim().isNotEmpty,
      );
      if (problemTask != null) {
        final slotIndex = openSlots[cursor++];
        slots[slotIndex] = _fromBacklog(slotIndex, problemTask);
        usedTaskIds.add(problemTask.id);
        usedProblemKeys.add(problemTask.problemKey!);
      }
    }

    // 4. Fill any remaining open slots with highest-priority remaining backlog items.
    while (cursor < openSlots.length) {
      final nextTask = _pickBest(
        backlog,
        usedTaskIds: usedTaskIds,
        usedProblemKeys: usedProblemKeys,
        predicate: (_) => true,
      );
      if (nextTask == null) break;
      final slotIndex = openSlots[cursor++];
      slots[slotIndex] = _fromBacklog(slotIndex, nextTask);
      usedTaskIds.add(nextTask.id);
      if (nextTask.problemKey != null) {
        usedProblemKeys.add(nextTask.problemKey!);
      }
    }

    return _orderedSlots(slots);
  }

  static BacklogCandidate? _pickBest(
    List<BacklogCandidate> backlog, {
    required Set<String> usedTaskIds,
    required Set<String> usedProblemKeys,
    required bool Function(BacklogCandidate) predicate,
  }) {
    BacklogCandidate? best;
    for (final candidate in backlog) {
      if (!predicate(candidate)) continue;
      if (_isDuplicate(
        candidate.id,
        candidate.problemKey,
        usedTaskIds,
        usedProblemKeys,
      )) {
        continue;
      }
      if (best == null || candidate.priority > best.priority) {
        best = candidate;
      }
    }
    return best;
  }

  static PlanSlotItem _fromBacklog(int slotIndex, BacklogCandidate task) {
    return PlanSlotItem(
      slotIndex: slotIndex,
      taskId: task.id,
      title: task.title,
      problemKey: task.problemKey,
      source: PlanSlotItem.sourceAuto,
      carriedFrom: null,
      isDone: false,
    );
  }

  static bool _isDuplicate(
    String? taskId,
    String? problemKey,
    Set<String> usedTaskIds,
    Set<String> usedProblemKeys,
  ) {
    if (taskId != null && usedTaskIds.contains(taskId)) return true;
    if (problemKey != null && usedProblemKeys.contains(problemKey)) return true;
    return false;
  }

  static List<PlanSlotItem> _orderedSlots(Map<int, PlanSlotItem> slots) {
    final indices = slots.keys.toList()..sort();
    return List<PlanSlotItem>.unmodifiable([
      for (final index in indices) slots[index]!,
    ]);
  }

  static String _previousDay(String day) {
    final parts = day.split('-');
    final dt = DateTime.utc(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    ).subtract(const Duration(days: 1));
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
