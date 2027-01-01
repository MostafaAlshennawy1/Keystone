import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;
import 'package:uuid/uuid.dart';

import '../../../core/database/local_database.dart';
import '../../../core/sync/synced_row_engine.dart';
import '../../../core/time/clock.dart';
import '../domain/habit_entities.dart';

/// Offline-first repository for recurring habits and daily completion logs.
class HabitRepository {
  HabitRepository({
    required LocalDatabase database,
    required SyncedRowEngine syncEngine,
    required Clock clock,
  }) : _database = database,
       _syncEngine = syncEngine,
       _clock = clock;

  static const Uuid _uuid = Uuid();

  final LocalDatabase _database;
  final SyncedRowEngine _syncEngine;
  final Clock _clock;

  static String formatLocalDay(DateTime date) {
    final l = date.toLocal();
    return '${l.year.toString().padLeft(4, '0')}-'
        '${l.month.toString().padLeft(2, '0')}-'
        '${l.day.toString().padLeft(2, '0')}';
  }

  Future<List<HabitEntity>> getActiveHabits() async {
    final db = await _database.database;
    final rows = await db.query(
      LocalDatabase.habitsTable,
      where: 'is_deleted = 0 AND archived = 0',
      orderBy: 'sort_order ASC, updated_at ASC',
    );
    return rows.map(HabitEntity.fromRow).toList();
  }

  Future<HabitEntity> createHabit(
    String title, {
    int targetDaysMask = 127,
  }) async {
    final habit = HabitEntity(
      id: _uuid.v4(),
      title: title.trim(),
      targetDaysMask: targetDaysMask,
      updatedAt: _clock.now().toUtc(),
      isSynced: false,
    );
    await _syncEngine.upsertRow(SyncedTable.habits, habit.toRow());
    return habit;
  }

  /// Toggles completion for [habitId] on [day] using deterministic PK so
  /// re-toggling done → undone → done works cleanly with LWW sync.
  Future<bool> toggleHabitForDay(String habitId, String day) async {
    final db = await _database.database;
    final id = HabitLog.deterministicId(habitId, day);
    final existing = await db.query(
      LocalDatabase.habitLogsTable,
      columns: const ['completed', 'is_deleted'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    final currentlyDone =
        existing.isNotEmpty &&
        ((existing.first['is_deleted'] as int?) ?? 0) == 0 &&
        ((existing.first['completed'] as int?) ?? 0) == 1;
    final nextDone = !currentlyDone;
    final log = HabitLog(
      id: id,
      habitId: habitId,
      day: day,
      completed: nextDone,
      isSynced: false,
      isDeleted: false,
      updatedAt: _clock.now().toUtc(),
    );
    await db.insert(
      LocalDatabase.habitLogsTable,
      log.toRow(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return nextDone;
  }

  /// Returns set of habit IDs completed on [day].
  Future<Set<String>> getCompletedHabitIdsForDay(String day) async {
    final db = await _database.database;
    final rows = await db.query(
      LocalDatabase.habitLogsTable,
      columns: const ['habit_id'],
      where: 'day = ? AND completed = 1 AND is_deleted = 0',
      whereArgs: [day],
    );
    return {for (final r in rows) r['habit_id'] as String};
  }

  /// Soft-deletes a habit and cascades soft-delete to its logs atomically.
  Future<void> deleteHabit(String habitId) async {
    final db = await _database.database;
    final nowIso = SyncedRowEngine.normalizeIsoUtc(
      _clock.now().toUtc().toIso8601String(),
    );
    await db.transaction((txn) async {
      await txn.update(
        LocalDatabase.habitsTable,
        {'is_deleted': 1, 'is_synced': 0, 'updated_at': nowIso},
        where: 'id = ?',
        whereArgs: [habitId],
      );
      await txn.update(
        LocalDatabase.habitLogsTable,
        {'is_deleted': 1, 'is_synced': 0, 'updated_at': nowIso},
        where: 'habit_id = ?',
        whereArgs: [habitId],
      );
    });
  }
}
