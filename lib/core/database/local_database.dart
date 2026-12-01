import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Manages the local SQLite database connection, schema creation, and indexes.
///
/// Supports optional [databaseFactoryOverride] and [databasePathOverride] so
/// Phase 6 unit tests can run cleanly against `sqflite_common_ffi` in memory.
class LocalDatabase {
  LocalDatabase({
    DatabaseFactory? databaseFactoryOverride,
    String? databasePathOverride,
  })  : _databaseFactoryOverride = databaseFactoryOverride,
        _databasePathOverride = databasePathOverride;

  static const String _databaseName = 'syncpulse.db';
  static const int _databaseVersion = 1;
  static const String tasksTable = 'tasks';

  final DatabaseFactory? _databaseFactoryOverride;
  final String? _databasePathOverride;

  Database? _database;

  /// Returns an open [Database] instance, initializing it lazily on first use.
  Future<Database> get database async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }
    _database = await _openDatabase();
    return _database!;
  }

  Future<Database> _openDatabase() async {
    final factory = _databaseFactoryOverride ?? databaseFactory;
    final dbPath = _databasePathOverride ??
        p.join(await factory.getDatabasesPath(), _databaseName);

    return factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _databaseVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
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
        updated_at TEXT NOT NULL
      )
    ''');

    // Speeds up active-list reads (is_deleted = 0) and pending sync queue scans.
    await db.execute('''
      CREATE INDEX idx_tasks_sync_state
      ON $tasksTable (is_deleted, is_synced)
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Future schema migrations go here (e.g., if (oldVersion < 2) ...).
  }

  /// Closes the underlying SQLite database (primarily used in tests/teardown).
  Future<void> close() async {
    if (_database != null && _database!.isOpen) {
      await _database!.close();
      _database = null;
    }
  }
}
