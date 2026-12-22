import 'dart:io';

import 'package:sqflite/sqflite.dart';

/// Returns the default native SQLite [DatabaseFactory] (Android/iOS/desktop).
DatabaseFactory resolveDefaultDatabaseFactory() => databaseFactory;

/// Deletes SQLite WAL/SHM sidecar files if present on disk.
Future<void> deleteDatabaseSidecars(String dbPath) async {
  for (final suffix in const ['-wal', '-shm']) {
    final sidecar = File('$dbPath$suffix');
    if (await sidecar.exists()) {
      await sidecar.delete();
    }
  }
}
