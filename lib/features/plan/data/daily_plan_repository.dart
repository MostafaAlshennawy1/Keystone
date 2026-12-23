import '../../../core/database/local_database.dart';
import '../../../core/sync/synced_row_engine.dart';
import '../../../core/time/clock.dart';
import '../domain/plan_generator.dart';

/// Persists Keystone's 3-slot daily plan in [LocalDatabase.dailyPlanTable]
/// using [SyncedRowEngine] (`SyncedTable.dailyPlan`) for LWW sync semantics.
class DailyPlanRepository {
  DailyPlanRepository({
    required LocalDatabase localDatabase,
    SyncedRowEngine? syncedRowEngine,
    Clock? clock,
  }) : _localDatabase = localDatabase,
       _engine = syncedRowEngine ?? SyncedRowEngine(localDatabase),
       _clock = clock ?? const SystemClock();

  final LocalDatabase _localDatabase;
  final SyncedRowEngine _engine;
  final Clock _clock;

  /// Returns non-deleted plan slots for [day] ordered ascending by `slot_index`.
  Future<List<PlanSlotItem>> getPlanForDay(String day) async {
    final db = await _localDatabase.database;
    final rows = await db.query(
      LocalDatabase.dailyPlanTable,
      where: 'day = ? AND is_deleted = 0',
      whereArgs: [day],
      orderBy: 'slot_index ASC',
    );
    return List<PlanSlotItem>.unmodifiable(rows.map(_rowToSlot));
  }

  /// Replaces the active plan slots for [day] and marks written rows unsynced.
  ///
  /// Any previously saved slot index missing from [slots] is soft-deleted.
  Future<void> savePlan(String day, List<PlanSlotItem> slots) async {
    final timestamp = _clock.now().toUtc().toIso8601String();
    final incomingIndices = <int>{};
    final rows = <Map<String, Object?>>[];

    for (final slot in slots) {
      incomingIndices.add(slot.slotIndex);
      rows.add({
        'id': _slotId(day, slot.slotIndex),
        'day': day,
        'slot_index': slot.slotIndex,
        'task_id': slot.taskId,
        'title': slot.title,
        'problem_key': slot.problemKey,
        'source': slot.source,
        'carried_from': slot.carriedFrom,
        'is_done': slot.isDone ? 1 : 0,
        'is_synced': 0,
        'is_deleted': 0,
        'updated_at': timestamp,
      });
    }

    if (rows.isNotEmpty) {
      await _engine.upsertBatch(SyncedTable.dailyPlan, rows);
    }

    final existing = await getPlanForDay(day);
    final deletedAt = _clock.now().toUtc();
    for (final item in existing) {
      if (!incomingIndices.contains(item.slotIndex)) {
        await _engine.softDelete(
          SyncedTable.dailyPlan,
          _slotId(day, item.slotIndex),
          deletedAt: deletedAt,
        );
      }
    }
  }

  /// Generates today's 3-slot plan using [PlanGenerator], persists it, and
  /// returns the persisted slots.
  Future<List<PlanSlotItem>> generateAndPersist(
    String today,
    List<BacklogCandidate> backlog,
  ) async {
    final existingToday = await getPlanForDay(today);
    final yesterday = await getPlanForDay(_previousDay(today));
    final yesterdayUnfinished = yesterday
        .where((item) => !item.isDone)
        .toList(growable: false);

    final generated = PlanGenerator.generate(
      today: today,
      existingToday: existingToday,
      yesterdayUnfinished: yesterdayUnfinished,
      backlog: backlog,
    );

    await savePlan(today, generated);
    return generated;
  }

  static String _slotId(String day, int slotIndex) => '$day:$slotIndex';

  static PlanSlotItem _rowToSlot(Map<String, Object?> row) {
    return PlanSlotItem(
      slotIndex: (row['slot_index'] as num).toInt(),
      taskId: row['task_id'] as String?,
      title: row['title'] as String? ?? '',
      problemKey: row['problem_key'] as String?,
      source: row['source'] as String? ?? PlanSlotItem.sourceAuto,
      carriedFrom: row['carried_from'] as String?,
      isDone: ((row['is_done'] as num?)?.toInt() ?? 0) != 0,
    );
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
