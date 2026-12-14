import 'package:sqflite/sqflite.dart';

import '../../../../core/database/local_database.dart';
import '../../../../core/errors/exceptions.dart';
import '../models/task_model.dart';

/// Contract for local SQLite persistence of tasks and sync metadata.
abstract interface class TaskLocalDataSource {
  Future<List<TaskModel>> getActiveTasks();

  Future<TaskModel?> getTaskById(String id);

  Future<void> upsertTask(TaskModel task);

  Future<void> markSoftDeleted(String id, DateTime updatedAt);

  Future<List<TaskModel>> getPendingSyncTasks();

  Future<void> markAsSynced(String id);

  Future<void> hardDeleteTask(String id);

  Future<List<String>> getSyncedActiveTaskIds();

  Future<void> reconcileRemoteTasks(List<TaskModel> remoteTasks);
}

/// SQLite-backed implementation of [TaskLocalDataSource].
class TaskLocalDataSourceImpl implements TaskLocalDataSource {
  TaskLocalDataSourceImpl(this._localDatabase);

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
  Future<void> hardDeleteTask(String id) => _guard(() async {
        final db = await _localDatabase.database;
        await db.delete(
          LocalDatabase.tasksTable,
          where: 'id = ?',
          whereArgs: [id],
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
        final db = await _localDatabase.database;
        await db.transaction((txn) async {
          for (final remote in remoteTasks) {
            final existing = await txn.query(
              LocalDatabase.tasksTable,
              where: 'id = ?',
              whereArgs: [remote.id],
              limit: 1,
            );

            if (existing.isEmpty) {
              await txn.insert(
                LocalDatabase.tasksTable,
                remote.toMap(),
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
              continue;
            }

            final local = TaskModel.fromMap(existing.first);
            // Preserve unsynced local edits/deletes; otherwise apply LWW.
            if (local.isSynced && remote.updatedAt.isAfter(local.updatedAt)) {
              await txn.insert(
                LocalDatabase.tasksTable,
                remote.toMap(),
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
          }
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
