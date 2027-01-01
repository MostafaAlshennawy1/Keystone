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

/// Moves the SQLite database file and its `-wal` / `-shm` sidecars into a
/// timestamped backup folder in the same directory. Returns the backup folder
/// path, or `null` if no files existed.
Future<String?> backupAndMoveDatabaseFiles(String dbPath) async {
  final dbFile = File(dbPath);
  final candidates = <File>[
    dbFile,
    File('$dbPath-wal'),
    File('$dbPath-shm'),
  ];
  final existing = <File>[];
  for (final f in candidates) {
    if (await f.exists()) existing.add(f);
  }
  if (existing.isEmpty) return null;

  final stamp = DateTime.now()
      .toUtc()
      .toIso8601String()
      .replaceAll(':', '-')
      .replaceAll('.', '-');
  final backupDir = Directory(
    '${dbFile.parent.path}${Platform.pathSeparator}keystone_backup_$stamp',
  );
  await backupDir.create(recursive: true);

  for (final f in existing) {
    final name = f.uri.pathSegments.last;
    final target = File('${backupDir.path}${Platform.pathSeparator}$name');
    try {
      await f.rename(target.path);
    } catch (_) {
      await f.copy(target.path);
      await f.delete();
    }
  }
  return backupDir.path;
}
