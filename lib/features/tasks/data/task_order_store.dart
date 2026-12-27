import 'dart:convert';

import '../../../core/database/local_database.dart';
import '../domain/entities/task_entity.dart';

/// Persists a user-defined task ordering in `app_settings` under
/// `'ui.task_order'` as a JSON list of task IDs.
class TaskOrderStore {
  TaskOrderStore(this._db);

  static const String settingsKey = 'ui.task_order';

  final LocalDatabase _db;

  /// Loads the persisted list of task IDs, returning an empty list if unset or
  /// malformed.
  Future<List<String>> load() async {
    try {
      final raw = await _db.getSetting(settingsKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<String>()
            .map((id) => id.trim())
            .where((id) => id.isNotEmpty)
            .toList(growable: false);
      }
    } catch (_) {
      // Ignore malformed stored order and fall back to default order.
    }
    return const [];
  }

  /// Persists [ids] as a JSON array in `app_settings`.
  Future<void> save(List<String> ids) async {
    await _db.setSetting(settingsKey, jsonEncode(ids));
  }

  /// Returns a new list with [tasks] sorted according to [order].
  /// Tasks absent from [order] keep their relative order at the end.
  List<TaskEntity> apply(List<TaskEntity> tasks, List<String> order) =>
      applyOrder(tasks, order);

  /// Static variant of [apply] for callers without a [TaskOrderStore] handle.
  static List<TaskEntity> applyOrder(
    List<TaskEntity> tasks,
    List<String> order,
  ) {
    if (order.isEmpty || tasks.length <= 1) {
      return List<TaskEntity>.of(tasks);
    }
    final rank = <String, int>{};
    for (var i = 0; i < order.length; i++) {
      rank.putIfAbsent(order[i], () => i);
    }
    final result = List<TaskEntity>.of(tasks);
    result.sort((a, b) {
      final ra = rank[a.id];
      final rb = rank[b.id];
      if (ra != null && rb != null) return ra.compareTo(rb);
      if (ra != null) return -1;
      if (rb != null) return 1;
      return 0;
    });
    return result;
  }
}
