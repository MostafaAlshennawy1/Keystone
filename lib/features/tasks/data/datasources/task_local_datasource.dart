import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../../../core/database/local_database.dart';
import '../../../../core/errors/exceptions.dart';
import '../models/task_model.dart';

/// Contract for local SQLite persistence of tasks and sync metadata.
abstract interface class TaskLocalDataSource {
  Future<List<TaskModel>> getActiveTasks();

  Future<TaskModel?> getTaskById(String id);

  Future<void> upsertTask(TaskModel task);

  /// Transactionally inserts/replaces many tasks (e.g. bulk import).
  Future<void> upsertTasks(List<TaskModel> tasks);

  Future<void> markSoftDeleted(String id, DateTime updatedAt);

  Future<List<TaskModel>> getPendingSyncTasks();

  Future<void> markAsSynced(String id);

  /// Transactionally marks many tasks as synced in one batch write.
  /// Each entry is `id -> updatedAt` captured before the push, so a task
  /// edited mid-flight is not incorrectly marked synced.
  Future<void> markAsSyncedBatch(Map<String, DateTime> taskVersions);

  Future<void> hardDeleteTask(String id);

  /// Transactionally hard-deletes many tasks in one batch write.
  /// Each entry is `id -> updatedAt`; rows changed mid-flight are preserved.
  Future<void> hardDeleteTasks(Map<String, DateTime> taskVersions);

  /// Persisted sync watermark used for delta pulls; null before first sync.
  Future<DateTime?> getLastSyncAt();

  Future<void> setLastSyncAt(DateTime at);

  Future<List<String>> getSyncedActiveTaskIds();

  /// Returns `id -> updated_at` for the given synced, active task ids.
  Future<Map<String, DateTime>> getSyncedActiveTaskVersions(List<String> ids);

  Future<void> reconcileRemoteTasks(List<TaskModel> remoteTasks);
}

/// SQLite-backed implementation of [TaskLocalDataSource].
class TaskLocalDataSourceImpl implements TaskLocalDataSource {
  TaskLocalDataSourceImpl(this._localDatabase);

  static const String _syncWatermarkKey = 'last_sync_at';

  final LocalDatabase _localDatabase;

  @override
  Future<List<TaskModel>> getActiveTasks() => _guard(() async {
    final db = await _localDatabase.database;
    final rows = await db.query(
      LocalDatabase.tasksTable,
      where: 'is_deleted = ?',
      whereArgs: const [0],
      orderBy: 'is_completed ASC, priority DESC, updated_at DESC',
    );
    return rows.map(TaskModel.fromMap).toList();
  });

  @override
  Future<TaskModel?> getTaskById(String id) => _guard(() async {
    final db = await _localDatabase.database;
    final rows = await db.query(
      LocalDatabase.tasksTable,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return TaskModel.fromMap(rows.first);
  });

  @override
  Future<void> upsertTask(TaskModel task) => _guard(() async {
    final db = await _localDatabase.database;
    await db.insert(
      LocalDatabase.tasksTable,
      task.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  });

  @override
  Future<void> upsertTasks(List<TaskModel> tasks) => _guard(() async {
    if (tasks.isEmpty) return;
    final db = await _localDatabase.database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final task in tasks) {
        batch.insert(
          LocalDatabase.tasksTable,
          task.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  });

  @override
  Future<void> markSoftDeleted(String id, DateTime updatedAt) =>
      _guard(() async {
        final db = await _localDatabase.database;
        final utcIso = TaskModel.normalizeUtcIso(updatedAt);
        await db.transaction((txn) async {
          await txn.update(
            LocalDatabase.tasksTable,
            {
              'is_deleted': 1,
              'is_synced': 0,
              'updated_at': utcIso,
            },
            where: 'id = ?',
            whereArgs: [id],
          );
          // Item 19: clear any plan slots referencing the deleted task and
          // detach focus sessions while keeping their logged minutes.
          await txn.update(
            LocalDatabase.dailyPlanTable,
            {
              'is_deleted': 1,
              'is_synced': 0,
              'updated_at': utcIso,
            },
            where: 'task_id = ? AND is_deleted = 0',
            whereArgs: [id],
          );
          await txn.update(
            LocalDatabase.focusSessionsTable,
            {
              'task_id': null,
              'is_synced': 0,
              'updated_at': utcIso,
            },
            where: 'task_id = ?',
            whereArgs: [id],
          );
        });
      });

  @override
  Future<List<TaskModel>> getPendingSyncTasks() => _guard(() async {
    final db = await _localDatabase.database;
    final rows = await db.query(
      LocalDatabase.tasksTable,
      where: 'is_synced = ?',
      whereArgs: const [0],
      orderBy: 'updated_at ASC',
    );
    return rows.map(TaskModel.fromMap).toList();
  });

  @override
  Future<void> markAsSynced(String id) => _guard(() async {
    final db = await _localDatabase.database;
    await db.update(
      LocalDatabase.tasksTable,
      const {'is_synced': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  });

  @override
  Future<void> markAsSyncedBatch(Map<String, DateTime> taskVersions) =>
      _guard(() async {
        if (taskVersions.isEmpty) return;
        final db = await _localDatabase.database;
        await db.transaction((txn) async {
          final batch = txn.batch();
          for (final entry in taskVersions.entries) {
            batch.update(
              LocalDatabase.tasksTable,
              const {'is_synced': 1},
              where: 'id = ? AND updated_at = ?',
              whereArgs: [
                entry.key,
                TaskModel.normalizeUtcIso(entry.value),
              ],
            );
          }
          await batch.commit(noResult: true);
        });
      });

  @override
  Future<void> hardDeleteTask(String id) => _guard(() async {
    final db = await _localDatabase.database;
    await db.delete(LocalDatabase.tasksTable, where: 'id = ?', whereArgs: [id]);
  });

  @override
  Future<void> hardDeleteTasks(Map<String, DateTime> taskVersions) =>
      _guard(() async {
        if (taskVersions.isEmpty) return;
        final db = await _localDatabase.database;
        await db.transaction((txn) async {
          final batch = txn.batch();
          for (final entry in taskVersions.entries) {
            batch.delete(
              LocalDatabase.tasksTable,
              where: 'id = ? AND updated_at = ? AND is_deleted = 1',
              whereArgs: [
                entry.key,
                TaskModel.normalizeUtcIso(entry.value),
              ],
            );
          }
          await batch.commit(noResult: true);
        });
      });

  @override
  Future<DateTime?> getLastSyncAt() => _guard(() async {
    final raw = await _localDatabase.getSetting(_syncWatermarkKey);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  });

  @override
  Future<void> setLastSyncAt(DateTime at) => _guard(() async {
    await _localDatabase.setSetting(
      _syncWatermarkKey,
      at.toUtc().toIso8601String(),
    );
  });

  @override
  Future<List<String>> getSyncedActiveTaskIds() => _guard(() async {
    final db = await _localDatabase.database;
    final rows = await db.query(
      LocalDatabase.tasksTable,
      columns: const ['id'],
      where: 'is_deleted = ? AND is_synced = ?',
      whereArgs: const [0, 1],
    );
    return rows.map((row) => row['id'] as String).toList();
  });

  @override
  Future<Map<String, DateTime>> getSyncedActiveTaskVersions(
    List<String> ids,
  ) => _guard(() async {
    if (ids.isEmpty) return const {};
    final db = await _localDatabase.database;
    final result = <String, DateTime>{};
    const chunkSize = 500;
    for (var i = 0; i < ids.length; i += chunkSize) {
      final chunk = ids.sublist(
        i,
        i + chunkSize > ids.length ? ids.length : i + chunkSize,
      );
      final rows = await db.query(
        LocalDatabase.tasksTable,
        columns: const ['id', 'updated_at'],
        where:
            'is_deleted = ? AND is_synced = ? AND id IN (${List.filled(chunk.length, '?').join(',')})',
        whereArgs: [0, 1, ...chunk],
      );
      for (final row in rows) {
        result[row['id'] as String] =
            DateTime.parse(row['updated_at'] as String).toUtc();
      }
    }
    return result;
  });

  @override
  Future<void> reconcileRemoteTasks(List<TaskModel> remoteTasks) =>
      _guard(() async {
        if (remoteTasks.isEmpty) return;
        final db = await _localDatabase.database;
        await db.transaction((txn) async {
          final batch = txn.batch();
          for (final remote in remoteTasks) {
            batch.rawInsert(
              '''INSERT INTO ${LocalDatabase.tasksTable} (
                id, title, description, priority, due_date, is_completed,
                is_synced, is_deleted, updated_at, category, recurrence,
                subtasks_json, reminder_minutes, estimated_minutes, completed_at
              ) VALUES (?, ?, ?, ?, ?, ?, 1, ?, ?, ?, ?, ?, ?, ?, ?)
              ON CONFLICT(id) DO UPDATE SET
                title = excluded.title,
                description = excluded.description,
                priority = excluded.priority,
                due_date = excluded.due_date,
                is_completed = excluded.is_completed,
                is_synced = 1,
                is_deleted = excluded.is_deleted,
                updated_at = CASE
                  WHEN excluded.is_deleted = 1 AND excluded.updated_at < ${LocalDatabase.tasksTable}.updated_at
                    THEN ${LocalDatabase.tasksTable}.updated_at
                  ELSE excluded.updated_at
                END,
                category = excluded.category,
                recurrence = excluded.recurrence,
                subtasks_json = excluded.subtasks_json,
                reminder_minutes = excluded.reminder_minutes,
                estimated_minutes = excluded.estimated_minutes,
                completed_at = excluded.completed_at
              WHERE (excluded.is_deleted = 1 AND ${LocalDatabase.tasksTable}.is_deleted = 0 AND excluded.updated_at >= ${LocalDatabase.tasksTable}.updated_at)
                 OR (
                   ${LocalDatabase.tasksTable}.is_deleted = 0
                   AND excluded.is_deleted = 0
                   AND excluded.updated_at > ${LocalDatabase.tasksTable}.updated_at
                 )''',
              <Object?>[
                remote.id,
                remote.title,
                remote.description,
                remote.priority.value,
                remote.dueDate == null
                    ? null
                    : TaskModel.normalizeUtcIso(remote.dueDate!),
                remote.isCompleted ? 1 : 0,
                remote.isDeleted ? 1 : 0,
                TaskModel.normalizeUtcIso(remote.updatedAt),
                remote.category.value,
                remote.recurrence.value,
                jsonEncode(remote.subtasks.map((s) => s.toJson()).toList()),
                remote.reminderMinutes,
                remote.estimatedMinutes,
                remote.completedAt == null
                    ? null
                    : TaskModel.normalizeUtcIso(remote.completedAt!),
              ],
            );
          }
          await batch.commit(noResult: true);
        });
      });

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on CacheException {
      rethrow;
    } catch (e) {
      throw CacheException(message: 'Local database error: $e');
    }
  }
}
