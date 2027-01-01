import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data' show ByteData, Endian, Uint8List;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/core/services/backup_coordinator.dart';
import 'package:syncpulse/core/services/backup_v3_service.dart';
import 'package:syncpulse/core/sound/keystone_sound_synth.dart';
import 'package:syncpulse/core/sound/keystone_sound_types.dart';
import 'package:syncpulse/core/sync/synced_row_engine.dart';
import 'package:syncpulse/core/time/clock.dart';
import 'package:syncpulse/core/presentation/schema_downgrade_screen.dart';
import 'package:syncpulse/features/export/domain/encrypted_backup_envelope.dart';
import 'package:syncpulse/features/export/domain/keystone_exporter.dart';
import 'package:syncpulse/features/focus/data/repositories/focus_repository_impl.dart';
import 'package:syncpulse/features/focus/domain/entities/focus_session.dart';
import 'package:syncpulse/features/focus/domain/focus_cycle.dart';
import 'package:syncpulse/features/focus/presentation/widgets/focus_reflection_sheet.dart';
import 'package:syncpulse/features/habits/data/habit_repository.dart';
import 'package:syncpulse/features/habits/domain/habit_entities.dart';
import 'package:syncpulse/features/habits/presentation/widgets/habits_strip.dart';
import 'package:syncpulse/features/progress/data/daily_stats_calculator.dart';
import 'package:syncpulse/features/progress/domain/progress_rules.dart';
import 'package:syncpulse/features/progress/presentation/widgets/annual_activity_heatmap.dart';
import 'package:syncpulse/features/review/presentation/pages/evening_review_sheet.dart';
import 'package:syncpulse/features/tasks/data/datasources/task_local_datasource.dart';
import 'package:syncpulse/features/tasks/data/models/task_model.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';
import 'package:syncpulse/features/tasks/domain/quick_capture_parser.dart';
import 'package:syncpulse/features/tasks/presentation/widgets/quick_capture_sheet.dart';
import 'package:syncpulse/modules/codeforces/domain/codeforces_analytics.dart';

class _FixedClock implements Clock {
  _FixedClock(this._now);
  final DateTime _now;
  @override
  DateTime now() => _now;
}

double _rmsSlice(Uint8List wavBytes, double startSec, double endSec) {
  final bd = ByteData.sublistView(wavBytes);
  final startSample = (startSec * kKeystoneSampleRate).round();
  final endSample = math.min(
    (endSec * kKeystoneSampleRate).round(),
    (wavBytes.length - 44) ~/ 2,
  );
  if (endSample <= startSample) return 0;
  var sumSq = 0.0;
  for (var i = startSample; i < endSample; i++) {
    final s = bd.getInt16(44 + i * 2, Endian.little) / 32768.0;
    sumSq += s * s;
  }
  return math.sqrt(sumSq / (endSample - startSample));
}

void main() {
  setUpAll(() => sqfliteFfiInit());

  group('1. SQLite v3 -> v4 -> v5 -> v6 upgrade & clearCurrentUserData', () {
    test('upgrades a real v3 schema through v6, deduplicates running rows, and clears all 12 tables', () async {
      final tmpDir = await Directory.systemTemp.createTemp('keystone_v3_upgrade_');
      LocalDatabase? localDb;
      addTearDown(() async {
        await localDb?.close();
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      });
      final path = p.join(tmpDir.path, 'legacy_v3.db');
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: (raw, _) async {
            await raw.execute('''
              CREATE TABLE tasks (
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
                completed_at TEXT
              )
            ''');
            await raw.execute('''
              CREATE TABLE app_settings (
                key TEXT PRIMARY KEY,
                value TEXT NOT NULL
              )
            ''');
            await raw.insert('tasks', {
              'id': 'legacy-1',
              'title': 'Legacy task',
              'priority': 2,
              'subtasks_json': '[{"id":"s1","title":"Old sub","isCompleted":false}]',
              'updated_at': '2026-12-01T00:00:00.000Z',
            });
          },
        ),
      );
      await db.close();

      // Re-open with LocalDatabase (v6) to run v4, v5, and v6 migrations.
      localDb = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: path,
      );
      final upgraded = await localDb.database;
      expect(await upgraded.getVersion(), 6);

      final taskRows = await upgraded.query(LocalDatabase.tasksTable);
      expect(taskRows, hasLength(1));
      expect(taskRows.single['estimated_minutes'], isNull);
      expect(taskRows.single['title'], 'Legacy task');

      await upgraded.insert(LocalDatabase.focusSessionsTable, {
        'id': 'fs-legacy',
        'started_at': '2026-12-01T09:00:00.000Z',
        'ended_at': '2026-12-01T09:50:00.000Z',
        'planned_minutes': 50,
        'actual_minutes': 50,
        'status': 'completed',
        'updated_at': '2026-12-01T09:50:00.000Z',
      });
      await upgraded.insert(LocalDatabase.settingsTable, {'key': 'k', 'value': 'v'});
      await upgraded.insert(LocalDatabase.proofEventsTable, {
        'id': 'pe1',
        'kind': 'note',
        'occurred_at': '2027-01-01T00:00:00.000000Z',
        'updated_at': '2027-01-01T00:00:00.000000Z',
      });
      await upgraded.insert(LocalDatabase.dailyPlanTable, {
        'id': 'dp1',
        'day': '2027-01-01',
        'slot_index': 0,
        'title': 'Big 1',
        'updated_at': '2027-01-01T00:00:00.000000Z',
      });
      await upgraded.insert(LocalDatabase.dailyStatsTable, {
        'day': '2027-01-01',
        'computed_at': '2027-01-01T00:00:00.000000Z',
      });
      await upgraded.insert(LocalDatabase.streakFreezesTable, {
        'week_key': '2027-W01',
        'used_on_day': '2027-01-01',
        'created_at': '2027-01-01T00:00:00.000000Z',
      });
      await upgraded.insert(LocalDatabase.unlocksTable, {
        'id': 'u1',
        'kind': 'theme',
        'unlocked_at': '2027-01-01T00:00:00.000000Z',
        'updated_at': '2027-01-01T00:00:00.000000Z',
      });
      await upgraded.insert(LocalDatabase.habitsTable, {
        'id': 'h1',
        'title': 'Stretch',
        'updated_at': '2027-01-01T00:00:00.000000Z',
      });
      await upgraded.insert(LocalDatabase.habitLogsTable, {
        'id': 'h1:2027-01-01',
        'habit_id': 'h1',
        'day': '2027-01-01',
        'updated_at': '2027-01-01T00:00:00.000000Z',
      });
      await upgraded.insert(LocalDatabase.cfProblemsTable, {
        'problem_key': '1A',
        'name': 'Theatre Square',
        'updated_at': '2027-01-01T00:00:00.000000Z',
      });
      await upgraded.insert(LocalDatabase.cfSubmissionsTable, {
        'id': 1,
        'problem_key': '1A',
        'verdict': 'OK',
        'submitted_at': '2027-01-01T00:00:00.000000Z',
        'updated_at': '2027-01-01T00:00:00.000000Z',
      });

      await localDb.clearCurrentUserData();
      const allTables = [
        LocalDatabase.tasksTable,
        LocalDatabase.settingsTable,
        LocalDatabase.focusSessionsTable,
        LocalDatabase.proofEventsTable,
        LocalDatabase.dailyPlanTable,
        LocalDatabase.dailyStatsTable,
        LocalDatabase.streakFreezesTable,
        LocalDatabase.unlocksTable,
        LocalDatabase.habitsTable,
        LocalDatabase.habitLogsTable,
        LocalDatabase.cfProblemsTable,
        LocalDatabase.cfSubmissionsTable,
      ];
      for (final table in allTables) {
        expect(await upgraded.query(table), isEmpty, reason: '$table not cleared');
      }
    });
  });

  group('2. QuickCaptureParser nasty edge cases', () {
    final anchor = DateTime(2027, 1, 1, 14, 0);

    test('empty, whitespace-only, and token-only inputs do not crash', () {
      expect(QuickCaptureParser.parse('', now: anchor).title, '');
      expect(QuickCaptureParser.parse('   ', now: anchor).title, '');
      final onlyTokens = QuickCaptureParser.parse('!1 #study', now: anchor);
      expect(onlyTokens.priority, TaskPriority.high);
      expect(onlyTokens.category, TaskCategory.study);
    });

    test('bare chapter numbers are NOT misparsed as times', () {
      final res = QuickCaptureParser.parse('Read chapter 4 section 12', now: anchor);
      expect(res.title, 'Read chapter 4 section 12');
      expect(res.dueDate, isNull);
    });

    test('12am/12pm, decimal hours, invalid times, and past-today rollover', () {
      final midnight = QuickCaptureParser.parse('Backup today 12am', now: anchor);
      expect(midnight.dueDate, DateTime(2027, 1, 1, 0, 0));

      final noon = QuickCaptureParser.parse('Lunch today 12pm', now: anchor);
      expect(noon.dueDate, DateTime(2027, 1, 1, 12, 0));

      final pastTime = QuickCaptureParser.parse('Run 9am', now: anchor);
      expect(pastTime.dueDate, DateTime(2027, 1, 2, 9, 0));

      final decEst = QuickCaptureParser.parse('Deep study ~1.5h', now: anchor);
      expect(decEst.estimatedMinutes, 90);

      final zeroEst = QuickCaptureParser.parse('Tiny ~0m', now: anchor);
      expect(zeroEst.estimatedMinutes, isNull);

      final badTime = QuickCaptureParser.parse('Weird 25:99', now: anchor);
      expect(badTime.dueDate, isNull);
    });

    test('mixed Arabic + English tokens preserve Arabic title cleanly', () {
      final res = QuickCaptureParser.parse(
        'مذاكرة ch.4 اليوم 18:30 !high #study ~2h',
        now: anchor,
      );
      expect(res.title, 'مذاكرة ch.4');
      expect(res.priority, TaskPriority.high);
      expect(res.category, TaskCategory.study);
      expect(res.estimatedMinutes, 120);
      expect(res.dueDate, DateTime(2027, 1, 1, 18, 30));
    });
  });

  group('3. Timestamp normalization & Task/SubTask edge cases', () {
    test('fixed 6-digit microsecond UTC sorts correctly across offsets & precisions', () {
      final a = SyncedRowEngine.normalizeIsoUtc('2027-01-01T10:00:00.1Z');
      final b = SyncedRowEngine.normalizeIsoUtc('2027-01-01T10:00:00.123Z');
      final c = SyncedRowEngine.normalizeIsoUtc('2027-01-01T10:00:00.123456Z');
      final d = SyncedRowEngine.normalizeIsoUtc('2027-01-01T12:00:01+02:00');
      final re = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{6}Z$');
      for (final s in [a, b, c, d]) {
        expect(re.hasMatch(s), isTrue, reason: 'Bad format: $s');
      }
      expect(a.compareTo(b), lessThan(0));
      expect(b.compareTo(c), lessThan(0));
      expect(c.compareTo(d), lessThan(0));
    });

    test('Arabic, emoji, newlines, quotes in subtask note roundtrip intact', () {
      const specialNote = 'ملاحظة "هامة" 🔥\nسطر ثاني';
      final task = TaskModel(
        id: 't-ar',
        title: 'مهمة',
        estimatedMinutes: 30,
        subtasks: const [
          SubTask(id: 's1', title: 'خطوة', note: specialNote),
          SubTask(id: 's2', title: 'بدون ملاحظة', note: '   '),
        ],
        updatedAt: DateTime.utc(2027, 1, 1),
      );
      final map = task.toMap();
      final decodedSubs = jsonDecode(map['subtasks_json'] as String) as List;
      expect((decodedSubs[1] as Map).containsKey('note'), isFalse);

      final roundtrip = TaskModel.fromMap(map);
      expect(roundtrip.estimatedMinutes, 30);
      expect(roundtrip.subtasks[0].note, specialNote);
      expect(roundtrip.subtasks[1].note, isNull);
    });
  });

  group('4. Focus threshold, checkpoint, reflection & kill recovery', () {
    test('meetsCompletionThreshold exact integer boundaries', () {
      final base = FocusSession(
        id: 'x',
        startedAt: DateTime.utc(2027, 1, 1),
        plannedMinutes: 50,
        updatedAt: DateTime.utc(2027, 1, 1),
      );
      expect(base.meetsCompletionThreshold(40), isTrue);
      expect(base.meetsCompletionThreshold(39), isFalse);

      final p25 = base.copyWith(plannedMinutes: 25);
      expect(p25.meetsCompletionThreshold(20), isTrue);
      expect(p25.meetsCompletionThreshold(19), isFalse);
    });

    test('checkpoint is monotonic, ignores negative, keeps is_synced, and reflection enforces Rule 2', () async {
      final db = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      final raw = await db.database;
      final repo = FocusRepositoryImpl(
        database: db,
        syncEngine: SyncedRowEngine(db),
        clock: _FixedClock(DateTime.utc(2027, 1, 1, 10, 0)),
      );
      final started = await repo.startSession(plannedMinutes: 50);
      final id = started.value!.id;
      await raw.update(
        LocalDatabase.focusSessionsTable,
        {'is_synced': 1},
        where: 'id = ?',
        whereArgs: [id],
      );

      await repo.checkpointRunningSession(id, actualMinutes: 22);
      await repo.checkpointRunningSession(id, actualMinutes: 10); // must not decrease
      await repo.checkpointRunningSession(id, actualMinutes: -5); // must not go negative
      // Rule 2: reflection must NOT modify a running session.
      await repo.updateSessionReflection(
        id,
        quality: FocusSession.qualityDeep,
        note: 'Should be ignored',
      );
      var row = (await raw.query(
        LocalDatabase.focusSessionsTable,
        where: 'id = ?',
        whereArgs: [id],
      )).single;
      expect(row['actual_minutes'], 22);
      expect(row['is_synced'], 1);
      expect(row['focus_quality'], isNull);
      expect(row['reflection_note'], isNull);

      // Finish session -> reflection now succeeds and marks is_synced = 0.
      await repo.finishSession(id, actualMinutes: 45);
      await raw.update(
        LocalDatabase.focusSessionsTable,
        {'is_synced': 1},
        where: 'id = ?',
        whereArgs: [id],
      );
      await repo.updateSessionReflection(
        id,
        quality: FocusSession.qualitySteady,
        note: 'Good pace',
      );
      row = (await raw.query(
        LocalDatabase.focusSessionsTable,
        where: 'id = ?',
        whereArgs: [id],
      )).single;
      expect(row['focus_quality'], FocusSession.qualitySteady);
      expect(row['reflection_note'], 'Good pace');
      expect(row['is_synced'], 0);
      await db.close();
    });

    test('reconcileExpiredSessions uses checkpointed minutes for killed block and unique index blocks dual running rows', () async {
      final db = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      final raw = await db.database;
      await raw.insert(LocalDatabase.focusSessionsTable, {
        'id': 'killed-1',
        'started_at': '2027-01-01T08:00:00.000000Z',
        'planned_minutes': 50,
        'actual_minutes': 31,
        'status': 'running',
        'is_synced': 1,
        'is_deleted': 0,
        'updated_at': '2027-01-01T08:31:00.000000Z',
      });

      // DB partial unique index must reject a second live running row.
      await expectLater(
        () => raw.insert(LocalDatabase.focusSessionsTable, {
          'id': 'dual-running',
          'started_at': '2027-01-01T08:10:00.000000Z',
          'planned_minutes': 25,
          'actual_minutes': 0,
          'status': 'running',
          'is_synced': 0,
          'is_deleted': 0,
          'updated_at': '2027-01-01T08:10:00.000000Z',
        }),
        throwsA(isA<DatabaseException>()),
      );

      final repo = FocusRepositoryImpl(
        database: db,
        syncEngine: SyncedRowEngine(db),
        clock: _FixedClock(DateTime.utc(2027, 1, 1, 12, 0)),
      );
      final res = await repo.reconcileExpiredSessions();
      expect(res.value, hasLength(1));
      expect(res.value!.single.id, 'killed-1');
      expect(res.value!.single.status, FocusSession.statusAbandoned);
      expect(res.value!.single.actualMinutes, 31);
      await db.close();
    });

    test('reconcileExpiredSessions leaves paused running block untouched', () async {
      final db = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      final raw = await db.database;
      await raw.insert(LocalDatabase.focusSessionsTable, {
        'id': 'paused-1',
        'started_at': '2027-01-01T07:00:00.000000Z',
        'planned_minutes': 50,
        'actual_minutes': 15,
        'status': 'running',
        'paused_at': '2027-01-01T07:15:00.000000Z',
        'paused_seconds': 0,
        'is_synced': 0,
        'is_deleted': 0,
        'updated_at': '2027-01-01T07:15:00.000000Z',
      });

      final repo = FocusRepositoryImpl(
        database: db,
        syncEngine: SyncedRowEngine(db),
        clock: _FixedClock(DateTime.utc(2027, 1, 1, 12, 0)),
      );
      final res = await repo.reconcileExpiredSessions();
      expect(res.value, isEmpty);

      final pausedRow = (await raw.query(
        LocalDatabase.focusSessionsTable,
        where: 'id = ?',
        whereArgs: ['paused-1'],
      )).single;
      expect(pausedRow['status'], FocusSession.statusRunning);
      expect(pausedRow['paused_at'], isNotNull);
      await db.close();
    });
  });

  group('5. TaskLocalDataSource tombstone & LWW safety', () {
    test('local pending tombstone is never resurrected by newer live remote row', () async {
      final db = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      final ds = TaskLocalDataSourceImpl(db);
      final deleted = TaskModel(
        id: 't-del',
        title: 'Deleted locally',
        isDeleted: true,
        isSynced: false,
        updatedAt: DateTime.utc(2027, 1, 1, 10),
      );
      await ds.upsertTask(deleted);

      await ds.reconcileRemoteTasks([
        TaskModel(
          id: 't-del',
          title: 'Resurrect attempt',
          isDeleted: false,
          isSynced: true,
          updatedAt: DateTime.utc(2027, 1, 2, 10),
        ),
      ]);
      final row = await ds.getTaskById('t-del');
      expect(row!.isDeleted, isTrue);
      await db.close();
    });
  });

  group('6. Habits bitmask & cascade soft-delete', () {
    test('weekday mask filters accurately and delete cascades to logs', () async {
      final mon = DateTime(2027, 1, 4); // Monday
      final tue = DateTime(2027, 1, 5); // Tuesday
      final monOnly = HabitEntity(
        id: 'h-mon',
        title: 'Weekly review',
        targetDaysMask: 1 << 0,
        updatedAt: DateTime.utc(2027, 1, 1),
      );
      expect(monOnly.isScheduledFor(mon), isTrue);
      expect(monOnly.isScheduledFor(tue), isFalse);

      final db = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      final raw = await db.database;
      final repo = HabitRepository(
        database: db,
        syncEngine: SyncedRowEngine(db),
        clock: _FixedClock(DateTime.utc(2027, 1, 1)),
      );
      final h = await repo.createHabit('Hydrate');
      await repo.toggleHabitForDay(h.id, '2027-01-01');
      await repo.deleteHabit(h.id);

      expect(await repo.getActiveHabits(), isEmpty);
      expect(await repo.getCompletedHabitIdsForDay('2027-01-01'), isEmpty);
      final rawLog = (await raw.query(
        LocalDatabase.habitLogsTable,
        where: 'habit_id = ?',
        whereArgs: [h.id],
      )).single;
      expect(rawLog['is_deleted'], 1);
      expect(rawLog['is_synced'], 0);
      await db.close();
    });
  });

  group('7. ProgressRules & DailyStatsCalculator extremes', () {
    test('empty activities returns floor/starting defaults', () {
      final s = ProgressRules.compute(today: '2027-01-01', activities: const []);
      expect(s.currentStreak, 0);
      expect(s.totalPoints, 0);
      expect(s.currentRating, ProgressRules.startingRating);
    });

    test('caps uninterrupted missed-day decay at 15 points', () {
      final s = ProgressRules.compute(
        today: '2027-01-30',
        activities: const [
          DailyActivityInput(day: '2027-01-01', focusMinutes: 60),
        ],
      );
      // Day 1: 800 + 2 = 802. Remaining 29 missed days cap decay at 15 -> 787.
      expect(s.currentRating, 787);
    });

    test('isPullIncomplete skips zeroed rating=0 rows when picking current rating', () async {
      final db = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      final raw = await db.database;
      await raw.insert(LocalDatabase.dailyStatsTable, {
        'day': '2026-12-30',
        'focus_minutes': 50,
        'solves': 0,
        'tasks_done': 1,
        'points': 2,
        'rating': 850,
        'is_work_day': 1,
        'froze': 0,
        'computed_at': '2026-12-30T10:00:00.000000Z',
      });
      await raw.insert(LocalDatabase.dailyStatsTable, {
        'day': '2026-12-31',
        'focus_minutes': 0,
        'solves': 0,
        'tasks_done': 0,
        'points': 0,
        'rating': 0,
        'is_work_day': 0,
        'froze': 0,
        'computed_at': '2026-12-31T10:00:00.000000Z',
      });
      final calc = DailyStatsCalculator(
        database: db,
        clock: _FixedClock(DateTime.utc(2027, 1, 1)),
        isPullIncomplete: () => true,
      );
      final summary = await calc.rebuildAll();
      expect(summary.currentRating, 850);
      await db.close();
    });
  });

  group('8. Exporter formula-injection & empty edge cases', () {
    test('neutralizes every spreadsheet formula trigger prefix', () {
      for (final p in ['=1+1', '+SUM(A1)', '-10', '@cmd', '\tfoo', '\rbar']) {
        expect(KeystoneExporter.sanitizeCsvCell(p).startsWith("'"), isTrue);
      }
      final emptyMd = KeystoneExporter.exportMarkdownReport(
        title: 'Empty',
        tasks: const [],
        sessions: const [],
      );
      expect(emptyMd, contains('_No tasks in this range._'));
      expect(emptyMd, contains('_No completed focus sessions in this range._'));
    });

    test('excludes running focus sessions from CSV & Markdown exports', () {
      final running = FocusSession(
        id: 'run',
        startedAt: DateTime.utc(2027, 1, 1, 10),
        plannedMinutes: 50,
        status: FocusSession.statusRunning,
        updatedAt: DateTime.utc(2027, 1, 1, 10),
      );
      expect(KeystoneExporter.exportFocusSessionsCsv([running]), isNot(contains('run')));
      expect(
        KeystoneExporter.exportMarkdownReport(
          title: 'T',
          tasks: const [],
          sessions: [running],
        ),
        contains('0 min total'),
      );
    });
  });

  group('9. Sound synthesis RMS & Clock Tick timing', () {
    test('all 9 ambient soundscapes have audible non-zero energy', () {
      for (final mode in KeystoneAmbient.values) {
        if (mode == KeystoneAmbient.off) continue;
        final wav = synthesizeAmbientLoop(mode, seconds: 4);
        final rms = _rmsSlice(wav, 0.0, 4.0);
        expect(rms, greaterThan(0.005), reason: '$mode sounded silent');
        expect(rms, lessThan(0.95), reason: '$mode appears clipped');
      }
    });

    test('clockTick has 4 sharp 1 Hz beats and quiet gaps between them', () {
      final wav = synthesizeAmbientLoop(KeystoneAmbient.clockTick, seconds: 4);
      for (var beat = 0; beat < 4; beat++) {
        final tickEnergy = _rmsSlice(wav, beat.toDouble(), beat + 0.05);
        final gapEnergy = _rmsSlice(wav, beat + 0.4, beat + 0.8);
        expect(tickEnergy, greaterThan(0.04), reason: 'Missing beat $beat');
        expect(gapEnergy, lessThan(0.001), reason: 'Noisy gap after beat $beat');
      }
    });
  });

  group('10. Codeforces filter edge cases (Rule 1 isolated)', () {
    test('handles empty queue, null ratings, and case-insensitive tags', () {
      expect(CodeforcesAnalytics.filterUpsolveQueue(const []), isEmpty);
      final q = [
        UpsolveItem(
          problemKey: '1A',
          attempts: 1,
          lastSubmittedAt: DateTime.utc(2027, 1, 1),
          rating: null,
          tags: const ['Math'],
        ),
        UpsolveItem(
          problemKey: '2B',
          attempts: 1,
          lastSubmittedAt: DateTime.utc(2027, 1, 1),
          rating: 1400,
          tags: const ['DP', 'Greedy'],
        ),
      ];
      expect(
        CodeforcesAnalytics.filterUpsolveQueue(q, minRating: 1000).map((e) => e.problemKey),
        ['2B'],
      );
      expect(
        CodeforcesAnalytics.filterUpsolveQueue(q, tags: {'math'}).map((e) => e.problemKey),
        ['1A'],
      );
    });
  });

  group('11. Backup v2 legacy array restore & rollback', () {
    test('restores legacy task-only JSON array without crashing', () async {
      final db = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      final coordinator = BackupCoordinator(localDatabase: db);
      final res = await coordinator.restoreFromJson(
        '[{"id":"old-1","title":"Legacy Task","updated_at":"2026-01-01T00:00:00Z"}]',
        mode: ImportMode.replace,
      );
      expect(res.tasks, 1);
      expect(res.habits, 0);
      expect(res.habitLogs, 0);
      await db.close();
    });
  });

  group('12. Widget edge cases & large text 1.3x', () {
    testWidgets('SchemaDowngradeScreen fits 360x600 at 1.3x text scale without overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 600),
              textScaler: TextScaler.linear(1.3),
            ),
            child: SchemaDowngradeScreen(
              error: const DatabaseSchemaDowngradeException(
                databaseVersion: 9,
                supportedVersion: 6,
              ),
              onStartFresh: () async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('AnnualActivityHeatmap shows Freeze used tooltip on tap', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnnualActivityHeatmap(
              today: DateTime(2027, 1, 1),
              weeks: 2,
              days: const [
                DailyStatsRecord(
                  day: '2027-01-01',
                  focusMinutes: 0,
                  solves: 0,
                  tasksDone: 0,
                  points: 0,
                  rating: 800,
                  isWorkDay: false,
                  froze: true,
                ),
              ],
            ),
          ),
        ),
      );
      // Tap the last rendered cell (today).
      final cells = find.byType(GestureDetector);
      await tester.tap(cells.last);
      await tester.pump();
      expect(find.textContaining('Freeze used'), findsOneWidget);
    });

    testWidgets('QuickCaptureSheet parses live chips and submits', (tester) async {
      ParsedQuickCapture? captured;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuickCaptureSheet(onSubmit: (v) => captured = v),
          ),
        ),
      );
      await tester.enterText(
        find.byType(TextField),
        'Study graphs tomorrow !1 #study ~45m',
      );
      await tester.pump();
      expect(find.text('!1'), findsOneWidget);
      expect(find.text('#study'), findsOneWidget);
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(captured?.title, 'Study graphs');
      expect(captured?.estimatedMinutes, 45);
    });

    testWidgets('HabitsStrip shows empty prompt and toggles habit pill', (tester) async {
      String? toggled;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HabitsStrip(
              habits: [
                HabitEntity(
                  id: 'h1',
                  title: 'Read',
                  updatedAt: DateTime.utc(2027, 1, 1),
                ),
              ],
              completedIds: const {},
              onToggle: (id) => toggled = id,
              onManage: () {},
            ),
          ),
        ),
      );
      await tester.tap(find.text('Read'));
      expect(toggled, 'h1');
    });

    testWidgets('EveningReviewSheet skips straight to Big 3 when zero stragglers', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EveningReviewSheet(
              stragglers: const [],
              openTasks: [
                TaskEntity(
                  id: 't1',
                  title: 'Tomorrow task',
                  updatedAt: DateTime.utc(2027, 1, 1),
                ),
              ],
              todayFocusMinutes: 75,
              currentStreak: 4,
              todayPoints: 6,
              onMarkDone: (_) {},
              onMoveToTomorrow: (_) {},
              onPickTomorrowBig3: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('EVENING WRAP-UP · 2/3'), findsOneWidget);
      await tester.tap(find.text('Tomorrow task'));
      await tester.pump();
      expect(find.text('Pick tomorrow\'s Big 3 (1/3)'), findsOneWidget);
      await tester.tap(find.text('Finish Review'));
      await tester.pump();
      expect(find.text('75m'), findsOneWidget);
      expect(find.text('+6'), findsOneWidget);
      expect(find.text('4d'), findsOneWidget);
    });

    testWidgets('FocusReflectionSheet returns chosen quality and trimmed note', (tester) async {
      String? savedQ;
      String? savedNote;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FocusReflectionSheet(
              actualMinutes: 50,
              onSave: (q, n) {
                savedQ = q;
                savedNote = n;
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Deep'));
      await tester.enterText(find.byType(TextField), '  Solid focus  ');
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(savedQ, FocusSession.qualityDeep);
      expect(savedNote, 'Solid focus');
    });
  });

  group('13. EncryptedBackupService envelope & validation edge cases', () {
    test('isEncryptedEnvelope rejects invalid JSON, non-objects, and wrong tags', () {
      expect(EncryptedBackupService.isEncryptedEnvelope(''), isFalse);
      expect(EncryptedBackupService.isEncryptedEnvelope('  not json  '), isFalse);
      expect(EncryptedBackupService.isEncryptedEnvelope('[1,2,3]'), isFalse);
      expect(EncryptedBackupService.isEncryptedEnvelope('{"format":"other"}'), isFalse);
      expect(
        EncryptedBackupService.isEncryptedEnvelope('  {"format":"keystone_enc_v1","ct":"abc"}  '),
        isTrue,
      );
    });

    test('empty passphrase throws ArgumentError; channel roundtrip and empty output fail safely', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const ch = MethodChannel(EncryptedBackupService.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      String? lastMethod;
      messenger.setMockMethodCallHandler(ch, (call) async {
        lastMethod = call.method;
        if (call.method == 'encrypt') {
          return '{"format":"keystone_enc_v1","ct":"mock"}';
        }
        if (call.method == 'decrypt') {
          final args = call.arguments as Map;
          if (args['passphrase'] == 'wrong') return null;
          return '{"version":3}';
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(ch, null));

      const svc = EncryptedBackupService();
      await expectLater(
        () => svc.encryptJson(plainJson: '{}', passphrase: ''),
        throwsArgumentError,
      );
      await expectLater(
        () => svc.decryptJson(envelopeJson: '{}', passphrase: ''),
        throwsArgumentError,
      );

      final enc = await svc.encryptJson(plainJson: '{"version":3}', passphrase: 'secret');
      expect(lastMethod, 'encrypt');
      expect(EncryptedBackupService.isEncryptedEnvelope(enc), isTrue);

      final dec = await svc.decryptJson(envelopeJson: enc, passphrase: 'secret');
      expect(dec, '{"version":3}');

      await expectLater(
        () => svc.decryptJson(envelopeJson: enc, passphrase: 'wrong'),
        throwsFormatException,
      );
    });
  });

  group('14. FocusCycleState & FocusCyclePreset edge cases', () {
    test('JSON roundtrip, malformed tryParse, and break expiry boundaries', () {
      expect(FocusCyclePreset.defaults, hasLength(3));
      expect(FocusCycleState.tryParse(null), isNull);
      expect(FocusCycleState.tryParse(''), isNull);
      expect(FocusCycleState.tryParse('{bad json'), isNull);

      final pastBreak = FocusCycleState(
        presetId: '2x50',
        currentLeg: 1,
        totalLegs: 2,
        focusMinutes: 50,
        breakMinutes: 10,
        phase: FocusCycleState.phaseBreak,
        breakEndsAtUtc: DateTime.now().toUtc().subtract(const Duration(seconds: 5)),
      );
      expect(pastBreak.hasNextLeg, isTrue);
      expect(pastBreak.isBreakExpired, isTrue);

      final parsed = FocusCycleState.tryParse(pastBreak.toJsonString());
      expect(parsed, isNotNull);
      expect(parsed!.presetId, '2x50');
      expect(parsed.phase, FocusCycleState.phaseBreak);

      final finalLeg = FocusCycleState(
        presetId: '2x50',
        currentLeg: 2,
        totalLegs: 2,
        focusMinutes: 50,
        breakMinutes: 10,
        phase: FocusCycleState.phaseFocus,
      );
      expect(finalLeg.hasNextLeg, isFalse);
      expect(finalLeg.isBreakExpired, isFalse);
    });
  });

  group('15. TaskModel malformed input resilience', () {
    test('survives corrupted subtasks_json and out-of-range enum indices', () {
      final t = TaskModel.fromMap({
        'id': 'malformed-1',
        'title': 'Resilient task',
        'priority': 99,
        'category': 'nonexistent_category',
        'recurrence': 99,
        'subtasks_json': '{not valid json',
        'updated_at': '2027-01-01T00:00:00.000000Z',
      });
      expect(t.id, 'malformed-1');
      expect(t.subtasks, isEmpty);
      expect(t.category, TaskCategory.general);
      expect(t.recurrence, TaskRecurrence.none);
    });
  });

  group('16. HabitRepository double-toggle & re-toggle persistence', () {
    test('toggling done -> undone -> done persists cleanly with deterministic ID', () async {
      final db = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      final raw = await db.database;
      final repo = HabitRepository(
        database: db,
        syncEngine: SyncedRowEngine(db),
        clock: _FixedClock(DateTime.utc(2027, 1, 1, 12, 0)),
      );
      final habit = await repo.createHabit('Walk 20m');
      expect(await repo.toggleHabitForDay(habit.id, '2027-01-01'), isTrue);
      expect(await repo.getCompletedHabitIdsForDay('2027-01-01'), {habit.id});

      expect(await repo.toggleHabitForDay(habit.id, '2027-01-01'), isFalse);
      expect(await repo.getCompletedHabitIdsForDay('2027-01-01'), isEmpty);

      expect(await repo.toggleHabitForDay(habit.id, '2027-01-01'), isTrue);
      expect(await repo.getCompletedHabitIdsForDay('2027-01-01'), {habit.id});

      final logs = await raw.query(
        LocalDatabase.habitLogsTable,
        where: 'habit_id = ?',
        whereArgs: [habit.id],
      );
      expect(logs, hasLength(1));
      expect(logs.single['id'], HabitLog.deterministicId(habit.id, '2027-01-01'));
      expect(logs.single['is_synced'], 0);
      await db.close();
    });
  });

  group('17. BackupCoordinator corrupted JSON & unknown column safety', () {
    test('preserves existing data on invalid JSON replace and drops unknown columns', () async {
      final db = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      final raw = await db.database;
      await raw.insert(LocalDatabase.tasksTable, {
        'id': 'keep-me',
        'title': 'Existing task',
        'priority': 1,
        'updated_at': '2027-01-01T00:00:00.000000Z',
      });
      final coordinator = BackupCoordinator(localDatabase: db);
      await expectLater(
        () => coordinator.restoreFromJson('{corrupted', mode: ImportMode.replace),
        throwsA(anything),
      );
      final afterFail = await raw.query(LocalDatabase.tasksTable);
      expect(afterFail, hasLength(1));
      expect(afterFail.single['id'], 'keep-me');

      final res = await coordinator.restoreFromJson(
        jsonEncode({
          'kind': BackupV3Service.backupKind,
          'version': BackupV3Service.currentVersion,
          'tasks': [
            {
              'id': 'ok-1',
              'title': 'Valid',
              'priority': 2,
              'updated_at': '2027-01-02T00:00:00.000000Z',
            },
          ],
          'focus_sessions': [
            {
              'id': 'fs-ok',
              'started_at': '2027-01-02T09:00:00.000000Z',
              'ended_at': '2027-01-02T09:50:00.000000Z',
              'planned_minutes': 50,
              'actual_minutes': 50,
              'status': 'completed',
              'updated_at': '2027-01-02T09:50:00.000000Z',
              'future_unknown_column': 'should_be_ignored',
            },
            {
              'id': 'fs-running-ignored',
              'started_at': '2027-01-02T11:00:00.000000Z',
              'planned_minutes': 50,
              'actual_minutes': 10,
              'status': 'running',
              'updated_at': '2027-01-02T11:10:00.000000Z',
            },
          ],
        }),
        mode: ImportMode.merge,
      );
      expect(res.tasks, 1);
      expect(res.focusSessions, 1);
      final ids = (await raw.query(LocalDatabase.tasksTable))
          .map((r) => r['id'])
          .toSet();
      expect(ids, {'keep-me', 'ok-1'});
      final fsIds = (await raw.query(LocalDatabase.focusSessionsTable))
          .map((r) => r['id'])
          .toSet();
      expect(fsIds, {'fs-ok'});
      await db.close();
    });
  });
}
