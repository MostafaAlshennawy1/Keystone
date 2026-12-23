import '../../../core/database/local_database.dart';
import '../../../core/sync/synced_row_engine.dart';
import '../../../core/time/clock.dart';
import '../domain/unlock_evaluator.dart';

/// SQLite-backed repository for reading and granting user unlocks and rentals.
class UnlocksRepository {
  UnlocksRepository({
    required LocalDatabase database,
    required SyncedRowEngine syncEngine,
    Clock? clock,
  }) : _database = database,
       _syncEngine = syncEngine,
       _clock = clock ?? const SystemClock();

  final LocalDatabase _database;
  final SyncedRowEngine _syncEngine;
  final Clock _clock;

  /// Returns all persisted unlock and rental records, newest first.
  Future<List<UnlockRecord>> getRecords() async {
    final db = await _database.database;
    final rows = await db.query(
      LocalDatabase.unlocksTable,
      orderBy: 'unlocked_at DESC',
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  /// Persists [record] via [SyncedRowEngine] using LWW conflict resolution.
  ///
  /// Returns `true` if the row was inserted or updated, `false` if skipped.
  Future<bool> grantUnlock(UnlockRecord record) {
    final updatedAt = _clock.now().toUtc().toIso8601String();
    return _syncEngine.upsertRow(SyncedTable.unlocks, {
      'id': record.id,
      'kind': record.kind,
      'cost_points': record.costPoints,
      'unlocked_at': record.unlockedAt.toUtc().toIso8601String(),
      'expires_at': record.expiresAt?.toUtc().toIso8601String(),
      'is_synced': 0,
      'updated_at': updatedAt,
    });
  }

  /// Returns the set of unlock IDs active at [now].
  Future<Set<String>> activeIds(DateTime now) async {
    final records = await getRecords();
    return UnlockEvaluator.activeUnlocks(records, now);
  }

  UnlockRecord _fromRow(Map<String, Object?> row) {
    final expiresAtRaw = row['expires_at'] as String?;
    return UnlockRecord(
      id: row['id'] as String,
      kind: row['kind'] as String,
      costPoints: (row['cost_points'] as int?) ?? 0,
      unlockedAt: DateTime.parse(row['unlocked_at'] as String).toUtc(),
      expiresAt: expiresAtRaw == null || expiresAtRaw.isEmpty
          ? null
          : DateTime.parse(expiresAtRaw).toUtc(),
    );
  }
}
