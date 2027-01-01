import 'package:sqflite/sqflite.dart';

import '../database/local_database.dart';

/// Metadata describing a SQLite table managed by [SyncedRowEngine].
class SyncedTable {
  const SyncedTable({
    required this.tableName,
    required this.primaryKey,
    required this.versionColumn,
    required this.supportsSoftDelete,
    this.hasSyncFlag = true,
  });

  final String tableName;
  final String primaryKey;
  final String versionColumn;
  final bool supportsSoftDelete;
  final bool hasSyncFlag;

  static const SyncedTable focusSessions = SyncedTable(
    tableName: LocalDatabase.focusSessionsTable,
    primaryKey: 'id',
    versionColumn: 'updated_at',
    supportsSoftDelete: true,
  );

  static const SyncedTable proofEvents = SyncedTable(
    tableName: LocalDatabase.proofEventsTable,
    primaryKey: 'id',
    versionColumn: 'updated_at',
    supportsSoftDelete: true,
  );

  static const SyncedTable dailyPlan = SyncedTable(
    tableName: LocalDatabase.dailyPlanTable,
    primaryKey: 'id',
    versionColumn: 'updated_at',
    supportsSoftDelete: true,
  );

  static const SyncedTable unlocks = SyncedTable(
    tableName: LocalDatabase.unlocksTable,
    primaryKey: 'id',
    versionColumn: 'updated_at',
    supportsSoftDelete: false,
  );

  static const SyncedTable habits = SyncedTable(
    tableName: LocalDatabase.habitsTable,
    primaryKey: 'id',
    versionColumn: 'updated_at',
    supportsSoftDelete: true,
  );

  static const SyncedTable habitLogs = SyncedTable(
    tableName: LocalDatabase.habitLogsTable,
    primaryKey: 'id',
    versionColumn: 'updated_at',
    supportsSoftDelete: true,
  );

  static const SyncedTable dailyStats = SyncedTable(
    tableName: LocalDatabase.dailyStatsTable,
    primaryKey: 'day',
    versionColumn: 'computed_at',
    supportsSoftDelete: false,
    hasSyncFlag: false,
  );

  static const SyncedTable streakFreezes = SyncedTable(
    tableName: LocalDatabase.streakFreezesTable,
    primaryKey: 'week_key',
    versionColumn: 'created_at',
    supportsSoftDelete: false,
    hasSyncFlag: false,
  );

  static const SyncedTable cfProblems = SyncedTable(
    tableName: LocalDatabase.cfProblemsTable,
    primaryKey: 'problem_key',
    versionColumn: 'updated_at',
    supportsSoftDelete: false,
    hasSyncFlag: false,
  );

  static const SyncedTable cfSubmissions = SyncedTable(
    tableName: LocalDatabase.cfSubmissionsTable,
    primaryKey: 'id',
    versionColumn: 'updated_at',
    supportsSoftDelete: false,
    hasSyncFlag: false,
  );

  static const List<SyncedTable> all = [
    focusSessions,
    proofEvents,
    dailyPlan,
    unlocks,
    habits,
    habitLogs,
    dailyStats,
    streakFreezes,
    cfProblems,
    cfSubmissions,
  ];

  static SyncedTable? byName(String tableName) {
    for (final table in all) {
      if (table.tableName == tableName) return table;
    }
    return null;
  }
}

/// Generic Last-Write-Wins (LWW) row synchronization engine backed by [LocalDatabase].
class SyncedRowEngine {
  SyncedRowEngine(this._db);

  static const int _maxSqlVariablesPerChunk = 500;

  final LocalDatabase _db;

  /// Normalizes valid ISO-8601 timestamps to fixed-width 6-digit microsecond
  /// UTC `Z` form so SQLite ASCII comparisons and PostgREST keyset cursors match
  /// identically across Web (ms precision) and Android/Postgres (us precision).
  static String normalizeIsoUtc(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    final utc = parsed.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    String six(int n) => n.toString().padLeft(6, '0');
    final micros = utc.microsecond + utc.millisecond * 1000;
    return '${utc.year.toString().padLeft(4, '0')}-${two(utc.month)}-${two(utc.day)}'
        'T${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)}'
        '.${six(micros)}Z';
  }

  /// Upserts [row] into [table] if no existing row is present or if [row]'s
  /// version timestamp is newer than or equal to the stored row.
  ///
  /// Returns `true` if the row was inserted or updated, `false` if skipped.
  Future<bool> upsertRow(SyncedTable table, Map<String, Object?> row) async {
    final db = await _db.database;
    return db.transaction((txn) => _upsertInExecutor(txn, table, row));
  }

  /// Atomically upserts [rows] into [table] using LWW conflict resolution.
  ///
  /// Returns the number of rows inserted or updated.
  Future<int> upsertBatch(
    SyncedTable table,
    List<Map<String, Object?>> rows,
  ) async {
    if (rows.isEmpty) return 0;
    final db = await _db.database;
    return db.transaction(
      (txn) => upsertBatchInTransaction(txn, table, rows),
    );
  }

  /// Upserts [rows] into [table] within an existing [executor]/transaction
  /// using LWW conflict resolution.
  ///
  /// Returns the number of rows inserted or updated.
  Future<int> upsertBatchInTransaction(
    DatabaseExecutor executor,
    SyncedTable table,
    List<Map<String, Object?>> rows,
  ) async {
    if (rows.isEmpty) return 0;
    var applied = 0;
    for (final row in rows) {
      if (await _upsertInExecutor(executor, table, row)) {
        applied++;
      }
    }
    return applied;
  }

  /// Returns rows for [table] with [SyncedTable.versionColumn] greater than or
  /// equal to [afterTimestamp] (or all rows when [afterTimestamp] is null/empty),
  /// ordered ascending by [SyncedTable.versionColumn], then [SyncedTable.primaryKey].
  Future<List<Map<String, Object?>>> getRowsSince(
    SyncedTable table,
    String? afterTimestamp, {
    int? limit,
  }) async {
    final db = await _db.database;
    final hasCursor = afterTimestamp != null && afterTimestamp.isNotEmpty;
    return db.query(
      table.tableName,
      where: hasCursor ? '${table.versionColumn} >= ?' : null,
      whereArgs: hasCursor ? [normalizeIsoUtc(afterTimestamp)] : null,
      orderBy: '${table.versionColumn} ASC, ${table.primaryKey} ASC',
      limit: limit,
    );
  }

  /// Returns unsynced rows for [table] ordered ascending by [SyncedTable.versionColumn].
  ///
  /// For tables without an `is_synced` column (e.g. `daily_stats`, `streak_freezes`),
  /// returns all rows ordered by [SyncedTable.versionColumn].
  Future<List<Map<String, Object?>>> pendingRows(
    SyncedTable table, {
    int? limit,
  }) async {
    final db = await _db.database;
    return db.query(
      table.tableName,
      where: table.hasSyncFlag ? 'is_synced = 0' : null,
      orderBy: '${table.versionColumn} ASC',
      limit: limit,
    );
  }

  /// Marks rows matching [keys] as synced (`is_synced = 1`) in chunked batches.
  ///
  /// When [expectedVersions] is supplied, each row is updated only if its
  /// [SyncedTable.versionColumn] still matches the pushed version so local
  /// edits made while a push was in flight are never cleared (Item 13).
  Future<int> markSyncedBatch(
    SyncedTable table,
    List<Object> keys, {
    Map<Object, String>? expectedVersions,
  }) async {
    if (!table.hasSyncFlag || keys.isEmpty) return 0;
    final db = await _db.database;
    return db.transaction((txn) async {
      var updated = 0;
      if (expectedVersions != null) {
        for (final key in keys) {
          final version = expectedVersions[key];
          if (version == null) continue;
          updated += await txn.rawUpdate(
            'UPDATE ${table.tableName} SET is_synced = 1 '
            'WHERE ${table.primaryKey} = ? AND ${table.versionColumn} = ?',
            [key, version],
          );
        }
        return updated;
      }
      for (var i = 0; i < keys.length; i += _maxSqlVariablesPerChunk) {
        final end = (i + _maxSqlVariablesPerChunk < keys.length)
            ? i + _maxSqlVariablesPerChunk
            : keys.length;
        final chunk = keys.sublist(i, end);
        final placeholders = List.filled(chunk.length, '?').join(', ');
        updated += await txn.rawUpdate(
          'UPDATE ${table.tableName} SET is_synced = 1 '
          'WHERE ${table.primaryKey} IN ($placeholders)',
          chunk,
        );
      }
      return updated;
    });
  }

  /// Soft-deletes the row identified by [key], setting `is_deleted = 1`,
  /// updating [SyncedTable.versionColumn], and clearing `is_synced` when present.
  ///
  /// Throws [UnsupportedError] if [SyncedTable.supportsSoftDelete] is `false`.
  Future<bool> softDelete(
    SyncedTable table,
    Object key, {
    DateTime? deletedAt,
  }) async {
    if (!table.supportsSoftDelete) {
      throw UnsupportedError(
        'Table "${table.tableName}" does not support soft delete.',
      );
    }

    final db = await _db.database;
    final timestamp = (deletedAt ?? DateTime.now()).toUtc().toIso8601String();
    final values = <String, Object?>{
      'is_deleted': 1,
      table.versionColumn: timestamp,
      if (table.hasSyncFlag) 'is_synced': 0,
    };

    final count = await db.update(
      table.tableName,
      values,
      where: '${table.primaryKey} = ?',
      whereArgs: [key],
    );
    return count > 0;
  }

  Future<bool> _upsertInExecutor(
    DatabaseExecutor executor,
    SyncedTable table,
    Map<String, Object?> row,
  ) async {
    final key = row[table.primaryKey];
    if (key == null) {
      throw ArgumentError(
        'Row for "${table.tableName}" is missing primary key "${table.primaryKey}".',
      );
    }

    final incomingVersion = row[table.versionColumn];
    if (incomingVersion is! String || incomingVersion.isEmpty) {
      throw ArgumentError(
        'Row for "${table.tableName}" is missing version column "${table.versionColumn}".',
      );
    }

    final normalizedIncoming = normalizeIsoUtc(incomingVersion);

    final existing = await executor.query(
      table.tableName,
      columns: [table.versionColumn],
      where: '${table.primaryKey} = ?',
      whereArgs: [key],
      limit: 1,
    );

    if (existing.isNotEmpty) {
      final storedVersion = existing.first[table.versionColumn] as String?;
      if (storedVersion != null &&
          _compareVersions(normalizedIncoming, storedVersion) < 0) {
        return false;
      }
    }

    final rowToStore = normalizedIncoming == incomingVersion
        ? row
        : (Map<String, Object?>.from(row)
          ..[table.versionColumn] = normalizedIncoming);

    await executor.insert(
      table.tableName,
      rowToStore,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return true;
  }

  int _compareVersions(String incoming, String existing) {
    final incomingDt = DateTime.tryParse(incoming)?.toUtc();
    final existingDt = DateTime.tryParse(existing)?.toUtc();
    if (incomingDt != null && existingDt != null) {
      return incomingDt.compareTo(existingDt);
    }
    return incoming.compareTo(existing);
  }
}
