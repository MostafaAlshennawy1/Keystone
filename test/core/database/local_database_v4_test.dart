import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/core/sync/synced_row_engine.dart';
import 'package:syncpulse/core/time/clock.dart';

void main() {
  sqfliteFfiInit();

  late LocalDatabase localDb;
  late SyncedRowEngine engine;

  setUp(() {
    localDb = LocalDatabase(
      databaseFactoryOverride: databaseFactoryFfi,
      databasePathOverride: inMemoryDatabasePath,
    );
    engine = SyncedRowEngine(localDb);
  });

  tearDown(() async {
    await localDb.close();
  });

  test('schema v4 creates all 8 new tables and clears them on sign-out', () async {
    final db = await localDb.database;
    final tables = (await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table'",
    )).map((r) => r['name'] as String).toSet();

    for (final name in [
      LocalDatabase.focusSessionsTable,
      LocalDatabase.proofEventsTable,
      LocalDatabase.dailyPlanTable,
      LocalDatabase.dailyStatsTable,
      LocalDatabase.streakFreezesTable,
      LocalDatabase.unlocksTable,
      LocalDatabase.cfProblemsTable,
      LocalDatabase.cfSubmissionsTable,
    ]) {
      expect(tables.contains(name), isTrue, reason: 'Missing table $name');
    }

    await engine.upsertRow(SyncedTable.focusSessions, {
      'id': 'fs-1',
      'started_at': '2026-12-23T10:00:00Z',
      'planned_minutes': 50,
      'actual_minutes': 50,
      'status': 'completed',
      'kind': 'focus',
      'is_synced': 0,
      'is_deleted': 0,
      'updated_at': '2026-12-23T10:50:00Z',
    });

    await localDb.clearCurrentUserData();
    final remaining = await engine.pendingRows(SyncedTable.focusSessions);
    expect(remaining, isEmpty);
  });

  test('SyncedRowEngine LWW upsert skips stale writes and applies newer', () async {
    final appliedFirst = await engine.upsertRow(SyncedTable.proofEvents, {
      'id': 'pe-1',
      'kind': 'solve',
      'problem_key': '100A',
      'rating': 1100,
      'occurred_at': '2026-12-23T10:00:00Z',
      'is_synced': 0,
      'is_deleted': 0,
      'updated_at': '2026-12-23T10:05:00Z',
    });
    expect(appliedFirst, isTrue);

    final appliedStale = await engine.upsertRow(SyncedTable.proofEvents, {
      'id': 'pe-1',
      'kind': 'solve',
      'problem_key': '100A',
      'rating': 900,
      'occurred_at': '2026-12-23T10:00:00Z',
      'is_synced': 0,
      'is_deleted': 0,
      'updated_at': '2026-12-23T10:01:00Z',
    });
    expect(appliedStale, isFalse);

    final appliedNewer = await engine.upsertRow(SyncedTable.proofEvents, {
      'id': 'pe-1',
      'kind': 'solve',
      'problem_key': '100A',
      'rating': 1200,
      'occurred_at': '2026-12-23T10:00:00Z',
      'is_synced': 0,
      'is_deleted': 0,
      'updated_at': '2026-12-23T10:10:00Z',
    });
    expect(appliedNewer, isTrue);

    final rows = await engine.pendingRows(SyncedTable.proofEvents);
    expect(rows, hasLength(1));
    expect(rows.first['rating'], 1200);

    final marked = await engine.markSyncedBatch(SyncedTable.proofEvents, ['pe-1']);
    expect(marked, 1);
    expect(await engine.pendingRows(SyncedTable.proofEvents), isEmpty);
  });

  test('softDelete throws on tables without soft-delete and works on others', () async {
    await expectLater(
      () => engine.softDelete(SyncedTable.unlocks, 'u-1'),
      throwsUnsupportedError,
    );
    await expectLater(
      () => engine.softDelete(SyncedTable.dailyStats, '2026-12-23'),
      throwsUnsupportedError,
    );
    await expectLater(
      () => engine.softDelete(SyncedTable.streakFreezes, '2026-W52'),
      throwsUnsupportedError,
    );

    final clock = FixedClock(DateTime.utc(2026, 12, 23, 12, 0));
    await engine.upsertRow(SyncedTable.dailyPlan, {
      'id': 'dp-1',
      'day': '2026-12-23',
      'slot_index': 0,
      'title': 'Test plan slot',
      'source': 'auto',
      'is_done': 0,
      'is_synced': 1,
      'is_deleted': 0,
      'updated_at': clock.now().toIso8601String(),
    });
    clock.advance(const Duration(minutes: 5));
    final deleted = await engine.softDelete(
      SyncedTable.dailyPlan,
      'dp-1',
      deletedAt: clock.now(),
    );
    expect(deleted, isTrue);

    final pending = await engine.pendingRows(SyncedTable.dailyPlan);
    expect(pending, hasLength(1));
    expect(pending.first['is_deleted'], 1);
    expect(pending.first['is_synced'], 0);
  });

  test('FixedClock advances deterministically', () {
    final clock = FixedClock(DateTime.utc(2026, 12, 23, 8, 0));
    expect(clock.now(), DateTime.utc(2026, 12, 23, 8, 0));
    clock.advance(const Duration(minutes: 50));
    expect(clock.now(), DateTime.utc(2026, 12, 23, 8, 50));
  });
}
