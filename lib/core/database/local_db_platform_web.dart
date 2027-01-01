import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Returns the IndexedDB-backed WASM SQLite [DatabaseFactory] for Flutter Web.
DatabaseFactory resolveDefaultDatabaseFactory() => databaseFactoryFfiWeb;

/// No-op on web (IndexedDB has no WAL/SHM sidecar files).
Future<void> deleteDatabaseSidecars(String dbPath) async {}

/// Web/IndexedDB cannot move SQLite files aside on disk; returns `null`.
Future<String?> backupAndMoveDatabaseFiles(String dbPath) async => null;
