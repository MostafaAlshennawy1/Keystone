import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../features/tasks/data/models/task_model.dart';
import '../database/local_database.dart';
import 'backup_v3_service.dart';

/// Signature for transactional LWW batch upsert into a companion table.
typedef UpsertRowsCallback =
    Future<int> Function(
      DatabaseExecutor txn,
      String tableName,
      String primaryKey,
      String versionColumn,
      List<Map<String, Object?>> rows,
    );

/// Exact per-table row counts written during a backup restore.
class BackupRestoreResult {
  const BackupRestoreResult({
    required this.tasks,
    required this.focusSessions,
    required this.proofEvents,
    required this.dailyPlan,
    required this.dailyStats,
    required this.streakFreezes,
    required this.unlocks,
    this.habits = 0,
    this.habitLogs = 0,
    required this.cfProblems,
    required this.cfSubmissions,
    this.appSettings = 0,
  });

  final int tasks;
  final int focusSessions;
  final int proofEvents;
  final int dailyPlan;
  final int dailyStats;
  final int streakFreezes;
  final int unlocks;
  final int habits;
  final int habitLogs;
  final int cfProblems;
  final int cfSubmissions;
  final int appSettings;

  int get totalRestored =>
      tasks +
      focusSessions +
      proofEvents +
      dailyPlan +
      dailyStats +
      streakFreezes +
      unlocks +
      habits +
      habitLogs +
      cfProblems +
      cfSubmissions +
      appSettings;
}

class _CompanionTableSpec {
  const _CompanionTableSpec({
    required this.tableName,
    required this.primaryKey,
    required this.versionColumn,
    required this.hasIsSynced,
    required this.hasSoftDelete,
  });

  final String tableName;
  final String primaryKey;
  final String versionColumn;
  final bool hasIsSynced;
  final bool hasSoftDelete;
}

/// Coordinates exporting and atomically restoring all Keystone SQLite tables
/// using [BackupV3Service].
class BackupCoordinator {
  BackupCoordinator({
    required LocalDatabase localDatabase,
    BackupV3Service backupV3Service = const BackupV3Service(),
    UpsertRowsCallback? upsertRows,
  }) : _localDatabase = localDatabase,
       _backupV3Service = backupV3Service,
       _upsertRows = upsertRows;

  final LocalDatabase _localDatabase;
  final BackupV3Service _backupV3Service;
  final UpsertRowsCallback? _upsertRows;

  static const _focusSessionsSpec = _CompanionTableSpec(
    tableName: LocalDatabase.focusSessionsTable,
    primaryKey: 'id',
    versionColumn: 'updated_at',
    hasIsSynced: true,
    hasSoftDelete: true,
  );
  static const _proofEventsSpec = _CompanionTableSpec(
    tableName: LocalDatabase.proofEventsTable,
    primaryKey: 'id',
    versionColumn: 'updated_at',
    hasIsSynced: true,
    hasSoftDelete: true,
  );
  static const _dailyPlanSpec = _CompanionTableSpec(
    tableName: LocalDatabase.dailyPlanTable,
    primaryKey: 'id',
    versionColumn: 'updated_at',
    hasIsSynced: true,
    hasSoftDelete: true,
  );
  static const _dailyStatsSpec = _CompanionTableSpec(
    tableName: LocalDatabase.dailyStatsTable,
    primaryKey: 'day',
    versionColumn: 'computed_at',
    hasIsSynced: false,
    hasSoftDelete: false,
  );
  static const _streakFreezesSpec = _CompanionTableSpec(
    tableName: LocalDatabase.streakFreezesTable,
    primaryKey: 'week_key',
    versionColumn: 'created_at',
    hasIsSynced: false,
    hasSoftDelete: false,
  );
  static const _unlocksSpec = _CompanionTableSpec(
    tableName: LocalDatabase.unlocksTable,
    primaryKey: 'id',
    versionColumn: 'updated_at',
    hasIsSynced: true,
    hasSoftDelete: false,
  );
  static const _habitsSpec = _CompanionTableSpec(
    tableName: LocalDatabase.habitsTable,
    primaryKey: 'id',
    versionColumn: 'updated_at',
    hasIsSynced: true,
    hasSoftDelete: true,
  );
  static const _habitLogsSpec = _CompanionTableSpec(
    tableName: LocalDatabase.habitLogsTable,
    primaryKey: 'id',
    versionColumn: 'updated_at',
    hasIsSynced: true,
    hasSoftDelete: true,
  );
  static const _cfProblemsSpec = _CompanionTableSpec(
    tableName: LocalDatabase.cfProblemsTable,
    primaryKey: 'problem_key',
    versionColumn: 'updated_at',
    hasIsSynced: false,
    hasSoftDelete: false,
  );
  static const _cfSubmissionsSpec = _CompanionTableSpec(
    tableName: LocalDatabase.cfSubmissionsTable,
    primaryKey: 'id',
    versionColumn: 'updated_at',
    hasIsSynced: false,
    hasSoftDelete: false,
  );

  /// Exports all active tasks and all 8 companion tables to a v3 JSON string.
  Future<String> exportAllToJson({DateTime? exportedAt}) async {
    final db = await _localDatabase.database;

    final taskRows = await db.query(
      LocalDatabase.tasksTable,
      where: 'is_deleted = 0',
    );
    final tasks = taskRows.map(TaskModel.fromMap).toList();

    final focusSessions = await _readCompanionRows(
      db,
      _focusSessionsSpec,
      extraWhere: "status != 'running'",
    );
    final proofEvents = await _readCompanionRows(db, _proofEventsSpec);
    final dailyPlan = await _readCompanionRows(db, _dailyPlanSpec);
    final dailyStats = await _readCompanionRows(db, _dailyStatsSpec);
    final streakFreezes = await _readCompanionRows(db, _streakFreezesSpec);
    final unlocks = await _readCompanionRows(db, _unlocksSpec);
    final habits = await _readCompanionRows(db, _habitsSpec);
    final habitLogs = await _readCompanionRows(db, _habitLogsSpec);
    final cfProblems = await _readCompanionRows(db, _cfProblemsSpec);
    final cfSubmissions = await _readCompanionRows(db, _cfSubmissionsSpec);

    final baseJson = _backupV3Service.exportV3(
      tasks: tasks,
      focusSessions: focusSessions,
      proofEvents: proofEvents,
      dailyPlan: dailyPlan,
      dailyStats: dailyStats,
      streakFreezes: streakFreezes,
      unlocks: unlocks,
      habits: habits,
      habitLogs: habitLogs,
      cfProblems: cfProblems,
      cfSubmissions: cfSubmissions,
      exportedAt: exportedAt,
    );

    final settingsRows = await db.query(LocalDatabase.settingsTable);
    final exportableSettings = <Map<String, dynamic>>[
      for (final row in settingsRows)
        if (row['key'] is String && !_isExcludedSettingKey(row['key'] as String))
          {'key': row['key'] as String, 'value': row['value']?.toString() ?? ''},
    ];

    final payload = jsonDecode(baseJson) as Map<String, dynamic>;
    payload['app_settings'] = exportableSettings;
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Atomically restores a v2/v3 backup JSON payload into SQLite.
  ///
  /// All writes execute in a single transaction so any malformed row rolls
  /// back the entire restore. Tables with `is_synced` always have imported
  /// rows marked `is_synced = 0`.
  Future<BackupRestoreResult> restoreFromJson(
    String rawJson, {
    required ImportMode mode,
  }) async {
    final payload = _backupV3Service.parse(rawJson);
    final decodedRoot = jsonDecode(rawJson.trim());
    final rawSettings = decodedRoot is Map<String, dynamic>
        ? decodedRoot['app_settings']
        : null;
    final db = await _localDatabase.database;

    return db.transaction((txn) async {
      final tasksCount = await _restoreTasks(txn, payload.tasks, mode);

      final focusSessionsCount = await _restoreCompanion(
        txn,
        _focusSessionsSpec,
        payload.focusSessions,
        mode,
      );
      final proofEventsCount = await _restoreCompanion(
        txn,
        _proofEventsSpec,
        payload.proofEvents,
        mode,
      );
      final dailyPlanCount = await _restoreCompanion(
        txn,
        _dailyPlanSpec,
        payload.dailyPlan,
        mode,
      );
      final dailyStatsCount = await _restoreCompanion(
        txn,
        _dailyStatsSpec,
        payload.dailyStats,
        mode,
      );
      final streakFreezesCount = await _restoreCompanion(
        txn,
        _streakFreezesSpec,
        payload.streakFreezes,
        mode,
      );
      final unlocksCount = await _restoreCompanion(
        txn,
        _unlocksSpec,
        payload.unlocks,
        mode,
      );
      final habitsCount = await _restoreCompanion(
        txn,
        _habitsSpec,
        payload.habits,
        mode,
      );
      final habitLogsCount = await _restoreCompanion(
        txn,
        _habitLogsSpec,
        payload.habitLogs,
        mode,
      );
      final cfProblemsCount = await _restoreCompanion(
        txn,
        _cfProblemsSpec,
        payload.cfProblems,
        mode,
      );
      final cfSubmissionsCount = await _restoreCompanion(
        txn,
        _cfSubmissionsSpec,
        payload.cfSubmissions,
        mode,
      );
      final appSettingsCount = await _restoreAppSettings(
        txn,
        rawSettings,
        mode,
      );

      if (mode == ImportMode.replace) {
        await _resetSyncCursors(txn);
      }

      return BackupRestoreResult(
        tasks: tasksCount,
        focusSessions: focusSessionsCount,
        proofEvents: proofEventsCount,
        dailyPlan: dailyPlanCount,
        dailyStats: dailyStatsCount,
        streakFreezes: streakFreezesCount,
        unlocks: unlocksCount,
        habits: habitsCount,
        habitLogs: habitLogsCount,
        cfProblems: cfProblemsCount,
        cfSubmissions: cfSubmissionsCount,
        appSettings: appSettingsCount,
      );
    });
  }

  static bool _isExcludedSettingKey(String key) {
    final lower = key.toLowerCase();
    return lower.startsWith('sync.cursor.') ||
        lower == 'sync.last_summary' ||
        lower == 'last_sync_at' ||
        lower.contains('token') ||
        lower.contains('secret') ||
        lower.contains('password') ||
        lower.contains('auth') ||
        lower.contains('credential') ||
        lower.contains('api_key');
  }

  Future<int> _restoreAppSettings(
    Transaction txn,
    dynamic rawSettings,
    ImportMode mode,
  ) async {
    final entries = <Map<String, String>>[];
    if (rawSettings is List) {
      for (final item in rawSettings) {
        if (item is Map) {
          final key = item['key']?.toString();
          final value = item['value']?.toString();
          if (key != null && value != null && !_isExcludedSettingKey(key)) {
            entries.add({'key': key, 'value': value});
          }
        }
      }
    } else if (rawSettings is Map) {
      rawSettings.forEach((k, v) {
        final key = k.toString();
        if (v != null && !_isExcludedSettingKey(key)) {
          entries.add({'key': key, 'value': v.toString()});
        }
      });
    }

    if (mode == ImportMode.replace && rawSettings != null) {
      final existing = await txn.query(LocalDatabase.settingsTable);
      for (final row in existing) {
        final key = row['key'] as String?;
        if (key != null && !_isExcludedSettingKey(key)) {
          await txn.delete(
            LocalDatabase.settingsTable,
            where: 'key = ?',
            whereArgs: [key],
          );
        }
      }
    }

    for (final entry in entries) {
      await txn.insert(
        LocalDatabase.settingsTable,
        entry,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    return entries.length;
  }

  Future<void> _resetSyncCursors(Transaction txn) async {
    await txn.delete(
      LocalDatabase.settingsTable,
      where:
          "key = 'last_sync_at' OR key = 'sync.last_summary' OR key LIKE 'sync.cursor.%'",
    );
  }

  Future<Set<String>> _getTableColumns(
    DatabaseExecutor txn,
    String tableName,
  ) async {
    final info = await txn.rawQuery('PRAGMA table_info($tableName)');
    return {
      for (final row in info)
        if (row['name'] is String) row['name'] as String,
    };
  }

  Future<List<Map<String, dynamic>>> _readCompanionRows(
    Database db,
    _CompanionTableSpec spec, {
    String? extraWhere,
  }) async {
    final clauses = <String>[
      if (spec.hasSoftDelete) 'is_deleted = 0',
      if (extraWhere != null && extraWhere.isNotEmpty) extraWhere,
    ];
    final rows = await db.query(
      spec.tableName,
      where: clauses.isEmpty ? null : clauses.join(' AND '),
    );
    return rows.map((row) {
      final copy = Map<String, dynamic>.from(row);
      if (spec.hasIsSynced) {
        copy.remove('is_synced');
      }
      return copy;
    }).toList();
  }

  Future<int> _restoreTasks(
    Transaction txn,
    List<TaskModel> incoming,
    ImportMode mode,
  ) async {
    if (mode == ImportMode.replace) {
      await txn.delete(LocalDatabase.tasksTable);
      final toInsert = _backupV3Service.mergeTasks(
        const [],
        incoming,
        ImportMode.replace,
      );
      for (final task in toInsert) {
        final row = task.copyWith(isSynced: false).toMap();
        await txn.insert(
          LocalDatabase.tasksTable,
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      return toInsert.length;
    }

    final existingRows = await txn.query(LocalDatabase.tasksTable);
    final existing = existingRows.map(TaskModel.fromMap).toList();
    final existingById = {for (final t in existing) t.id: t};
    final incomingIds = {for (final t in incoming) t.id};

    final merged = _backupV3Service.mergeTasks(
      existing,
      incoming,
      ImportMode.merge,
    );

    var written = 0;
    for (final task in merged) {
      if (!incomingIds.contains(task.id)) continue;
      final prev = existingById[task.id];
      final shouldWrite =
          prev == null ||
          !task.updatedAt.toUtc().isBefore(prev.updatedAt.toUtc()) ||
          task.isCompleted != prev.isCompleted;
      if (!shouldWrite) continue;

      await txn.insert(
        LocalDatabase.tasksTable,
        task.copyWith(isSynced: false).toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      written++;
    }
    return written;
  }

  Future<int> _restoreCompanion(
    Transaction txn,
    _CompanionTableSpec spec,
    List<Map<String, dynamic>> rawRows,
    ImportMode mode,
  ) async {
    final validColumns = await _getTableColumns(txn, spec.tableName);
    final isFocusSessions = spec.tableName == LocalDatabase.focusSessionsTable;

    final prepared = <Map<String, Object?>>[];
    for (final entry in rawRows) {
      // Never import actively running focus sessions (prevents unique-index
      // violations during merge and honors Rule 2).
      if (isFocusSessions && entry['status'] == 'running') continue;

      final row = <String, Object?>{
        for (final kv in entry.entries)
          if (validColumns.isEmpty || validColumns.contains(kv.key))
            kv.key: kv.value,
      };
      if (spec.hasIsSynced) {
        row['is_synced'] = 0;
      }
      if (spec.hasSoftDelete && !row.containsKey('is_deleted')) {
        row['is_deleted'] = 0;
      }
      prepared.add(row);
    }

    if (mode == ImportMode.replace) {
      await txn.delete(spec.tableName);
      for (final row in prepared) {
        await txn.insert(
          spec.tableName,
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      return prepared.length;
    }

    if (prepared.isEmpty) return 0;

    final upsert = _upsertRows ?? _defaultLwwUpsert;
    return upsert(
      txn,
      spec.tableName,
      spec.primaryKey,
      spec.versionColumn,
      prepared,
    );
  }

  static Future<int> _defaultLwwUpsert(
    DatabaseExecutor txn,
    String tableName,
    String primaryKey,
    String versionColumn,
    List<Map<String, Object?>> rows,
  ) async {
    var written = 0;
    for (final row in rows) {
      final pkValue = row[primaryKey];
      if (pkValue == null) {
        throw FormatException(
          'Missing primary key "$primaryKey" for table "$tableName".',
        );
      }

      final existing = await txn.query(
        tableName,
        columns: [versionColumn],
        where: '$primaryKey = ?',
        whereArgs: [pkValue],
        limit: 1,
      );

      final shouldWrite =
          existing.isEmpty ||
          _isNewerOrEqual(row[versionColumn], existing.first[versionColumn]);

      if (shouldWrite) {
        await txn.insert(
          tableName,
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        written++;
      }
    }
    return written;
  }

  static bool _isNewerOrEqual(Object? incoming, Object? existing) {
    if (existing == null) return true;
    if (incoming == null) return false;

    final incomingStr = incoming.toString();
    final existingStr = existing.toString();

    final incomingDt = DateTime.tryParse(incomingStr)?.toUtc();
    final existingDt = DateTime.tryParse(existingStr)?.toUtc();
    if (incomingDt != null && existingDt != null) {
      return !incomingDt.isBefore(existingDt);
    }

    return incomingStr.compareTo(existingStr) >= 0;
  }
}
