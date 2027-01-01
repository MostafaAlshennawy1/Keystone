import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/core/sync/synced_row_engine.dart';
import 'package:syncpulse/core/time/clock.dart';
import 'package:syncpulse/features/focus/data/repositories/focus_repository_impl.dart';
import 'package:syncpulse/features/focus/domain/entities/focus_session.dart';
import 'package:syncpulse/features/progress/data/daily_stats_calculator.dart';
import 'package:syncpulse/features/progress/domain/progress_rules.dart';

class _FixedClock implements Clock {
  _FixedClock(this._now);
  final DateTime _now;
  @override
  DateTime now() => _now;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('Plan v2 Core Fixes', () {
    test('SyncedRowEngine.normalizeIsoUtc emits fixed 6-digit microsecond UTC', () {
      final a = SyncedRowEngine.normalizeIsoUtc('2026-04-05T08:00:00.123Z');
      final b = SyncedRowEngine.normalizeIsoUtc('2026-04-05T08:00:00.123456Z');
      expect(a, '2026-04-05T08:00:00.123000Z');
      expect(b, '2026-04-05T08:00:00.123456Z');
      // Fixed-width ASCII comparison must agree with chronological order.
      expect(a.compareTo(b), lessThan(0));
    });

    test('ProgressRules counts 400-day and 10-year-old solves with bounded empty rows', () {
      final summary = ProgressRules.compute(
        today: '2026-12-24',
        activities: const [
          DailyActivityInput(day: '2016-12-24', solveRatings: [1200]),
          DailyActivityInput(day: '2025-11-19', solveRatings: [1000]),
          DailyActivityInput(day: '2026-12-24', tasksDone: 1),
        ],
      );

      // 3 pts (1200) + 2 pts (1000) + 1 pt (task) = 6 lifetime pts.
      expect(summary.totalPoints, 6);
      // Bounded rows: 2 old active rows + 366 materialized days (365 back + today).
      expect(summary.days.length, lessThanOrEqualTo(370));
      expect(summary.currentRating, greaterThanOrEqualTo(ProgressRules.minRating));
    });

    test('DailyStatsCalculator zeroes rating on dropped days and cleans stale rating=800', () async {
      final db = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      final raw = await db.database;
      await raw.insert(LocalDatabase.dailyStatsTable, {
        'day': '2026-12-20',
        'focus_minutes': 0,
        'solves': 0,
        'tasks_done': 0,
        'points': 0,
        'rating': 800,
        'is_work_day': 0,
        'froze': 0,
        'computed_at': '2026-12-20T00:00:00.000000Z',
      });
      await raw.insert(LocalDatabase.dailyStatsTable, {
        'day': '2026-12-21',
        'focus_minutes': 50,
        'solves': 0,
        'tasks_done': 1,
        'points': 2,
        'rating': 802,
        'is_work_day': 1,
        'froze': 0,
        'computed_at': '2026-12-21T00:00:00.000000Z',
      });

      final calc = DailyStatsCalculator(
        database: db,
        clock: _FixedClock(DateTime.utc(2026, 12, 24, 12)),
      );
      await calc.rebuildAll();

      final row20 = (await raw.query(
        LocalDatabase.dailyStatsTable,
        where: 'day = ?',
        whereArgs: ['2026-12-20'],
      )).single;
      final row21 = (await raw.query(
        LocalDatabase.dailyStatsTable,
        where: 'day = ?',
        whereArgs: ['2026-12-21'],
      )).single;

      expect(row20['rating'], 0);
      expect(row21['rating'], 0);
      expect(row21['points'], 0);
      await db.close();
    });

    test('DailyStatsCalculator skips writes when isPullIncomplete returns true', () async {
      final db = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      final raw = await db.database;
      await raw.insert(LocalDatabase.dailyStatsTable, {
        'day': '2026-12-24',
        'focus_minutes': 50,
        'solves': 0,
        'tasks_done': 2,
        'points': 3,
        'rating': 802,
        'is_work_day': 1,
        'froze': 0,
        'computed_at': '2026-12-24T10:00:00.000000Z',
      });

      final calc = DailyStatsCalculator(
        database: db,
        clock: _FixedClock(DateTime.utc(2026, 12, 24, 12)),
        isPullIncomplete: () => true,
      );
      final summary = await calc.rebuildAll();

      expect(calc.isWaitingForFullSync, isTrue);
      expect(summary.totalPoints, 3);
      expect(summary.currentRating, 802);

      // Zero new rows written despite empty source tables.
      final rows = await raw.query(LocalDatabase.dailyStatsTable);
      expect(rows, hasLength(1));
      expect(rows.single['points'], 3);
      expect(rows.single['rating'], 802);
      await db.close();
    });

    test('FocusRepositoryImpl.checkpointRunningSession keeps is_synced untouched and ignores ended blocks', () async {
      final db = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      final raw = await db.database;
      final engine = SyncedRowEngine(db);
      final repo = FocusRepositoryImpl(
        database: db,
        syncEngine: engine,
        clock: _FixedClock(DateTime.utc(2026, 12, 24, 10, 0)),
      );

      final started = await repo.startSession(plannedMinutes: 50);
      final id = started.value!.id;
      await raw.update(
        LocalDatabase.focusSessionsTable,
        {'is_synced': 1},
        where: 'id = ?',
        whereArgs: [id],
      );

      await repo.checkpointRunningSession(id, actualMinutes: 17);
      final runningRow = (await raw.query(
        LocalDatabase.focusSessionsTable,
        where: 'id = ?',
        whereArgs: [id],
      )).single;
      expect(runningRow['actual_minutes'], 17);
      expect(runningRow['is_synced'], 1);

      // Finish session; subsequent late checkpoint must NOT overwrite it.
      await repo.finishSession(id, actualMinutes: 45);
      await repo.checkpointRunningSession(id, actualMinutes: 50);
      final endedRow = (await raw.query(
        LocalDatabase.focusSessionsTable,
        where: 'id = ?',
        whereArgs: [id],
      )).single;
      expect(endedRow['status'], FocusSession.statusCompleted);
      expect(endedRow['actual_minutes'], 45);
      await db.close();
    });
  });
}
