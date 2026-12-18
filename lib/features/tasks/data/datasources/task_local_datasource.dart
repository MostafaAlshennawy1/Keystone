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
  Future<void> markAsSyncedBatch(List<String> ids);

  Future<void> hardDeleteTask(String id);

  /// Transactionally hard-deletes many tasks in one batch write.
  Future<void> hardDeleteTasks(List<String> ids);

  /// Persisted sync watermark used for delta pulls; null before first sync.
  Future<DateTime?> getLastSyncAt();

  Future<void> setLastSyncAt(DateTime at);

  Future<List<String>> getSyncedActiveTaskIds();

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
        await db.update(
          LocalDatabase.tasksTable,
          {
            'is_deleted': 1,
            'is_synced': 0,
            'updated_at': updatedAt.toUtc().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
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
  Future<void> markAsSyncedBatch(List<String> ids) => _guard(() async {
    if (ids.isEmpty) return;
    final db = await _localDatabase.database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final id in ids) {
        batch.update(
          LocalDatabase.tasksTable,
          const {'is_synced': 1},
          where: 'id = ?',
          whereArgs: [id],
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
  Future<void> hardDeleteTasks(List<String> ids) => _guard(() async {
    if (ids.isEmpty) return;
    final db = await _localDatabase.database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final id in ids) {
        batch.delete(
          LocalDatabase.tasksTable,
          where: 'id = ?',
          whereArgs: [id],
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
  Future<void> reconcileRemoteTasks(List<TaskModel> remoteTasks) =>
      _guard(() async {
        if (remoteTasks.isEmpty) return;
        final db = await _localDatabase.database;
        await db.transaction((txn) async {
          // One scan for all local sync metadata instead of one query per
          // remote task (only the columns LWW needs are read here).
          final rows = await txn.query(
            LocalDatabase.tasksTable,
            columns: const ['id', 'is_synced', 'updated_at'],
          );
          final localById = <String, ({bool isSynced, DateTime updatedAt})>{
            for (final row in rows)
              row['id'] as String: (
                isSynced: (row['is_synced'] as num?)?.toInt() == 1,
                updatedAt:
                    DateTime.tryParse(
                      row['updated_at'] as String? ?? '',
                    )?.toUtc() ??
                    DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
              ),
          };

          final batch = txn.batch();
          for (final remote in remoteTasks) {
            final local = localById[remote.id];
            // Preserve unsynced local edits/deletes; otherwise apply LWW.
            if (local == null ||
                (local.isSynced && remote.updatedAt.isAfter(local.updatedAt))) {
              batch.insert(
                LocalDatabase.tasksTable,
                remote.toMap(),
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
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
