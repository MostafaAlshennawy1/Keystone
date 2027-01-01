import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb, ValueNotifier;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'local_db_platform.dart';

/// Manages the local SQLite database connection, schema creation, and indexes.
///
/// Supports optional [databaseFactoryOverride] and [databasePathOverride] so
/// unit tests can run cleanly against `sqflite_common_ffi` in memory.
class LocalDatabase {
  LocalDatabase({
    DatabaseFactory? databaseFactoryOverride,
    String? databasePathOverride,
  }) : _databaseFactoryOverride = databaseFactoryOverride,
       _databasePathOverride = databasePathOverride;

  static const String _defaultDatabaseName = 'keystone.db';
  static const int _databaseVersion = 6;
  static const String tasksTable = 'tasks';
  static const String settingsTable = 'app_settings';
  static const String focusSessionsTable = 'focus_sessions';
  static const String proofEventsTable = 'proof_events';
  static const String dailyPlanTable = 'daily_plan';
  static const String dailyStatsTable = 'daily_stats';
  static const String streakFreezesTable = 'streak_freezes';
  static const String unlocksTable = 'unlocks';
  static const String habitsTable = 'habits';
  static const String habitLogsTable = 'habit_logs';
  static const String cfProblemsTable = 'cf_problems';
  static const String cfSubmissionsTable = 'cf_submissions';

  final DatabaseFactory? _databaseFactoryOverride;
  final String? _databasePathOverride;

  String? _activeUserKey;
  Database? _database;
  Future<Database>? _openFuture;
  int _dbEpoch = 0;

  /// Emits when opening a database written by a newer schema version so the
  /// root app can present a single recoverable upgrade/reset screen.
  final ValueNotifier<DatabaseSchemaDowngradeException?>
  schemaDowngradeNotifier = ValueNotifier<DatabaseSchemaDowngradeException?>(
    null,
  );

  String get _resolvedDatabaseName {
    final key = _activeUserKey;
    if (key == null || key.isEmpty) {
      return _defaultDatabaseName;
    }
    return 'keystone_${_stableTag(key)}.db';
  }

  /// File name of the currently active (per-user) database, exposed so the
  /// native home-screen widget can open the same database file.
  String get activeDatabaseName => _resolvedDatabaseName;

  /// Switches the active SQLite database to the one scoped to [email].
  ///
  /// No-ops when [_databasePathOverride] is set (e.g. in-memory unit tests).
  Future<void> switchUser(String? email) async {
    if (_databasePathOverride != null) return;
    final trimmed = email?.trim().toLowerCase();
    final normalized = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    if (normalized == _activeUserKey) return;

    _dbEpoch++;
    await close();
    _activeUserKey = normalized;
    schemaDowngradeNotifier.value = null;
  }

  static String _stableTag(String value) {
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(value)) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  /// Returns an open [Database] instance, initializing it lazily on first use.
  Future<Database> get database async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }
    final openEpoch = _dbEpoch;
    _openFuture ??= _openDatabase()
        .then((db) async {
          if (openEpoch != _dbEpoch) {
            await db.close();
            // Re-open with the latest account/database key without recursing
            // directly into the `database` getter.
            return _openDatabase();
          }
          _database = db;
          schemaDowngradeNotifier.value = null;
          return db;
        })
        .catchError((Object error) {
          if (error is DatabaseSchemaDowngradeException) {
            schemaDowngradeNotifier.value = error;
          }
          throw error;
        })
        .whenComplete(() {
          _openFuture = null;
        });
    return _openFuture!;
  }

  Future<Database> _openDatabase() async {
    final factory = _databaseFactoryOverride ?? resolveDefaultDatabaseFactory();
    final dbPath =
        _databasePathOverride ??
        p.join(await factory.getDatabasesPath(), _resolvedDatabaseName);

    return factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _databaseVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
          if (!kIsWeb) {
            await db.rawQuery('PRAGMA busy_timeout = 5000');
            // WAL + NORMAL sync avoids a full fsync on every single-row write;
            // the larger cache/temp store keep list scans off disk.
            // These PRAGMAs return a result row when set, so they must go
            // through rawQuery — execute() (Android execSQL) rejects queries
            // that produce rows ("Queries can be performed using ...
            // rawQuery methods only"). The FFI test backend tolerates
            // execute() here, which is why this only failed on device.
            await db.rawQuery('PRAGMA journal_mode = WAL');
            await db.rawQuery('PRAGMA synchronous = NORMAL');
            await db.rawQuery('PRAGMA temp_store = MEMORY');
            await db.rawQuery('PRAGMA cache_size = -2000');
          }
        },
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
        onDowngrade: _onDowngrade,
      ),
    );
  }

  final Map<String, Set<String>> _tableColumnsCache = {};

  /// Returns the cached set of column names for [tableName] via PRAGMA table_info.
  Future<Set<String>> getTableColumns(String tableName) async {
    final cached = _tableColumnsCache[tableName];
    if (cached != null) return cached;
    final db = await database;
    final rows = await db.rawQuery('PRAGMA table_info($tableName)');
    final cols = {
      for (final r in rows)
        if (r['name'] is String) r['name'] as String,
    };
    _tableColumnsCache[tableName] = cols;
    return cols;
  }

  Future<void> _onDowngrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    throw DatabaseSchemaDowngradeException(
      databaseVersion: oldVersion,
      supportedVersion: newVersion,
    );
  }

  /// Idempotently adds [column] to [table] if not already present, so
  /// partially applied migrations can safely re-run.
  Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String columnDefinition,
  ) async {
    final info = await db.rawQuery('PRAGMA table_info($table)');
    final exists = info.any((row) => row['name'] == column);
    if (!exists) {
      await db.execute(
        'ALTER TABLE $table ADD COLUMN $column $columnDefinition',
      );
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $tasksTable (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        description TEXT,
        priority INTEGER NOT NULL,
        due_date TEXT,
        is_completed INTEGER NOT NULL DEFAULT 0,
        is_synced INTEGER NOT NULL DEFAULT 0,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'general',
        recurrence INTEGER NOT NULL DEFAULT 0,
        subtasks_json TEXT NOT NULL DEFAULT '[]',
        reminder_minutes INTEGER,
        estimated_minutes INTEGER,
        completed_at TEXT
      )
    ''');

    // Speeds up active-list reads (is_deleted = 0) and pending sync queue scans.
    await db.execute('''
      CREATE INDEX idx_tasks_sync_state
      ON $tasksTable (is_deleted, is_synced)
    ''');
    await _createIndexes(db);

    await _createSettingsTable(db);
    await _createV4TablesAndIndexes(db);
    await _createV6TablesAndIndexes(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _addColumnIfMissing(
        db,
        tasksTable,
        'category',
        "TEXT NOT NULL DEFAULT 'general'",
      );
      await _addColumnIfMissing(
        db,
        tasksTable,
        'recurrence',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        tasksTable,
        'subtasks_json',
        "TEXT NOT NULL DEFAULT '[]'",
      );
      await _addColumnIfMissing(
        db,
        tasksTable,
        'reminder_minutes',
        'INTEGER',
      );
      await _addColumnIfMissing(db, tasksTable, 'completed_at', 'TEXT');
      await _createSettingsTable(db);
    }
    if (oldVersion < 3) {
      await _createIndexes(db);
    }
    if (oldVersion < 4) {
      await _createV4TablesAndIndexes(db);
    }
    if (oldVersion < 5) {
      await _addColumnIfMissing(db, focusSessionsTable, 'paused_at', 'TEXT');
      await _addColumnIfMissing(
        db,
        focusSessionsTable,
        'paused_seconds',
        'INTEGER NOT NULL DEFAULT 0',
      );
      // Clean up any legacy duplicate running rows before adding unique index.
      await db.execute('''
        UPDATE $focusSessionsTable
        SET status = 'abandoned',
            ended_at = COALESCE(ended_at, updated_at),
            is_synced = 0
        WHERE status = 'running'
          AND is_deleted = 0
          AND id NOT IN (
            SELECT id FROM $focusSessionsTable
            WHERE status = 'running' AND is_deleted = 0
            ORDER BY started_at DESC
            LIMIT 1
          )
      ''');
      await db.execute('''
        CREATE UNIQUE INDEX IF NOT EXISTS idx_focus_sessions_single_running
        ON $focusSessionsTable (status)
        WHERE status = 'running' AND is_deleted = 0
      ''');
    }
    if (oldVersion < 6) {
      await _addColumnIfMissing(
        db,
        tasksTable,
        'estimated_minutes',
        'INTEGER',
      );
      await _addColumnIfMissing(
        db,
        focusSessionsTable,
        'reflection_note',
        'TEXT',
      );
      await _addColumnIfMissing(
        db,
        focusSessionsTable,
        'focus_quality',
        'TEXT',
      );
      await _createV6TablesAndIndexes(db);
    }
  }

  Future<void> _createV6TablesAndIndexes(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $habitsTable (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        target_days_mask INTEGER NOT NULL DEFAULT 127,
        sort_order INTEGER NOT NULL DEFAULT 0,
        archived INTEGER NOT NULL DEFAULT 0,
        is_synced INTEGER NOT NULL DEFAULT 0,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_habits_updated_at
      ON $habitsTable (updated_at)
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $habitLogsTable (
        id TEXT PRIMARY KEY,
        habit_id TEXT NOT NULL,
        day TEXT NOT NULL,
        completed INTEGER NOT NULL DEFAULT 1,
        is_synced INTEGER NOT NULL DEFAULT 0,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_habit_logs_day
      ON $habitLogsTable (day)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_habit_logs_habit_day
      ON $habitLogsTable (habit_id, day)
    ''');
  }

  Future<void> _createIndexes(Database db) async {
    // Partial index matching the pending-sync scan (is_synced = 0 ordered by
    // updated_at); the (is_deleted, is_synced) index cannot serve that query.
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_tasks_pending_sync
      ON $tasksTable (updated_at)
      WHERE is_synced = 0
    ''');
    // Covers the active-list ordering used by getActiveTasks.
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_tasks_active_order
      ON $tasksTable (is_deleted, is_completed, priority DESC, updated_at DESC)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_tasks_due_date
      ON $tasksTable (due_date)
      WHERE is_deleted = 0
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_tasks_completed_at
      ON $tasksTable (completed_at)
      WHERE is_completed = 1
    ''');
  }

  Future<void> _createSettingsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $settingsTable (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createV4TablesAndIndexes(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $focusSessionsTable (
        id TEXT PRIMARY KEY,
        task_id TEXT,
        started_at TEXT NOT NULL,
        ended_at TEXT,
        planned_minutes INTEGER NOT NULL DEFAULT 50,
        actual_minutes INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'running',
        kind TEXT NOT NULL DEFAULT 'focus',
        paused_at TEXT,
        paused_seconds INTEGER NOT NULL DEFAULT 0,
        reflection_note TEXT,
        focus_quality TEXT,
        is_synced INTEGER NOT NULL DEFAULT 0,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $proofEventsTable (
        id TEXT PRIMARY KEY,
        kind TEXT NOT NULL,
        problem_key TEXT,
        rating INTEGER,
        tags TEXT,
        occurred_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $dailyPlanTable (
        id TEXT PRIMARY KEY,
        day TEXT NOT NULL,
        slot_index INTEGER NOT NULL,
        task_id TEXT,
        title TEXT NOT NULL,
        problem_key TEXT,
        source TEXT NOT NULL DEFAULT 'auto',
        carried_from TEXT,
        is_done INTEGER NOT NULL DEFAULT 0,
        is_synced INTEGER NOT NULL DEFAULT 0,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $dailyStatsTable (
        day TEXT PRIMARY KEY,
        focus_minutes INTEGER NOT NULL DEFAULT 0,
        solves INTEGER NOT NULL DEFAULT 0,
        tasks_done INTEGER NOT NULL DEFAULT 0,
        points INTEGER NOT NULL DEFAULT 0,
        rating INTEGER NOT NULL DEFAULT 800,
        is_work_day INTEGER NOT NULL DEFAULT 0,
        froze INTEGER NOT NULL DEFAULT 0,
        computed_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $streakFreezesTable (
        week_key TEXT PRIMARY KEY,
        used_on_day TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $unlocksTable (
        id TEXT PRIMARY KEY,
        kind TEXT NOT NULL,
        cost_points INTEGER NOT NULL DEFAULT 0,
        unlocked_at TEXT NOT NULL,
        expires_at TEXT,
        is_synced INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $cfProblemsTable (
        problem_key TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        rating INTEGER,
        tags TEXT,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $cfSubmissionsTable (
        id INTEGER PRIMARY KEY,
        problem_key TEXT NOT NULL,
        verdict TEXT NOT NULL,
        submitted_at TEXT NOT NULL,
        rating INTEGER,
        tags TEXT,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_focus_sessions_started_at
      ON $focusSessionsTable (started_at)
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_focus_sessions_single_running
      ON $focusSessionsTable (status)
      WHERE status = 'running' AND is_deleted = 0
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_proof_events_occurred_at
      ON $proofEventsTable (occurred_at)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_daily_plan_day_slot
      ON $dailyPlanTable (day, slot_index)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_cf_submissions_problem_key
      ON $cfSubmissionsTable (problem_key)
    ''');
  }

  Future<String?> getSetting(String key) async {
    final db = await database;
    final rows = await db.query(
      settingsTable,
      columns: const ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setSetting(String key, String value) async {
    final db = await database;
    await db.insert(settingsTable, {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  bool get hasActiveUser => _activeUserKey != null;

  /// Deletes the active user's SQLite database (including WAL/SHM sidecars),
  /// or clears user tables when [_databasePathOverride] is active (tests).
  Future<void> clearCurrentUserData() async {
    if (_databasePathOverride != null) {
      final db = await database;
      await db.transaction((txn) async {
        await txn.delete(tasksTable);
        await txn.delete(settingsTable);
        await txn.delete(focusSessionsTable);
        await txn.delete(proofEventsTable);
        await txn.delete(dailyPlanTable);
        await txn.delete(dailyStatsTable);
        await txn.delete(streakFreezesTable);
        await txn.delete(unlocksTable);
        await txn.delete(habitsTable);
        await txn.delete(habitLogsTable);
        await txn.delete(cfProblemsTable);
        await txn.delete(cfSubmissionsTable);
      });
      return;
    }

    final dbName = _resolvedDatabaseName;
    await close();
    final factory = _databaseFactoryOverride ?? resolveDefaultDatabaseFactory();
    final dbDir = await factory.getDatabasesPath();
    final dbPath = p.join(dbDir, dbName);
    await factory.deleteDatabase(dbPath);
    await deleteDatabaseSidecars(dbPath);
    schemaDowngradeNotifier.value = null;
  }

  /// Moves the current database (and its `-wal`/`-shm` sidecars on native
  /// platforms) into a timestamped backup folder without deleting it, then
  /// opens a brand-new empty database so data can be pulled from the server.
  Future<String?> backupAndResetCurrentDatabase() async {
    if (_databasePathOverride != null) {
      await clearCurrentUserData();
      return null;
    }

    _dbEpoch++;
    final dbName = _resolvedDatabaseName;
    await close();
    final factory = _databaseFactoryOverride ?? resolveDefaultDatabaseFactory();
    final dbDir = await factory.getDatabasesPath();
    final dbPath = p.join(dbDir, dbName);

    String? backupDir;
    if (kIsWeb) {
      await factory.deleteDatabase(dbPath);
    } else {
      backupDir = await backupAndMoveDatabaseFiles(dbPath);
      await deleteDatabaseSidecars(dbPath);
    }
    schemaDowngradeNotifier.value = null;
    await database;
    return backupDir;
  }

  /// Closes the underlying SQLite database (primarily used in tests/teardown).
  Future<void> close() async {
    if (_openFuture != null) {
      try {
        await _openFuture;
      } catch (_) {}
    }
    if (_database != null && _database!.isOpen) {
      await _database!.close();
      _database = null;
    }
    _tableColumnsCache.clear();
  }
}

/// Thrown when opening a local database created by a newer app schema version.
class DatabaseSchemaDowngradeException implements Exception {
  const DatabaseSchemaDowngradeException({
    required this.databaseVersion,
    required this.supportedVersion,
  });

  final int databaseVersion;
  final int supportedVersion;

  @override
  String toString() =>
      'This database uses schema v$databaseVersion, but this version of '
      'Keystone supports up to v$supportedVersion. Update the app to open '
      'this data safely.';
}
