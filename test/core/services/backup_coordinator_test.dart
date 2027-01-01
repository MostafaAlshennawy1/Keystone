import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/core/services/backup_coordinator.dart';
import 'package:syncpulse/core/services/backup_v3_service.dart';
import 'package:syncpulse/features/tasks/data/models/task_model.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late LocalDatabase localDb;
  late BackupCoordinator coordinator;

  setUp(() async {
    localDb = LocalDatabase(
      databaseFactoryOverride: databaseFactoryFfi,
      databasePathOverride: inMemoryDatabasePath,
    );
    coordinator = BackupCoordinator(localDatabase: localDb);
    await localDb.database;
  });

  tearDown(() async {
    await localDb.close();
  });

  Future<void> seedAllTables(Database db) async {
    await db.insert(
      LocalDatabase.tasksTable,
      TaskModel(
        id: 't1',
        title: 'Active Task',
        isCompleted: true,
        isSynced: true,
        reminderMinutes: 30,
        subtasks: const [SubTask(id: 'sub1', title: 'Step 1', isCompleted: true)],
        completedAt: DateTime.utc(2026, 12, 24, 8, 0),
        updatedAt: DateTime.utc(2026, 12, 24, 8, 0),
      ).toMap(),
    );
    await db.insert(
      LocalDatabase.tasksTable,
      TaskModel(
        id: 't-del',
        title: 'Deleted Task',
        isDeleted: true,
        isSynced: true,
        updatedAt: DateTime.utc(2026, 12, 24, 7, 0),
      ).toMap(),
    );

    await db.insert(LocalDatabase.focusSessionsTable, {
      'id': 'fs1',
      'task_id': 't1',
      'started_at': '2026-12-24T07:00:00.000Z',
      'ended_at': '2026-12-24T07:50:00.000Z',
      'planned_minutes': 50,
      'actual_minutes': 50,
      'status': 'completed',
      'kind': 'focus',
      'is_synced': 1,
      'is_deleted': 0,
      'updated_at': '2026-12-24T07:50:00.000Z',
    });
    await db.insert(LocalDatabase.focusSessionsTable, {
      'id': 'fs-del',
      'started_at': '2026-12-24T06:00:00.000Z',
      'is_synced': 1,
      'is_deleted': 1,
      'updated_at': '2026-12-24T06:30:00.000Z',
    });

    await db.insert(LocalDatabase.proofEventsTable, {
      'id': 'pe1',
      'kind': 'cf_solve',
      'problem_key': '1900A',
      'rating': 800,
      'tags': '["greedy"]',
      'occurred_at': '2026-12-24T08:00:00.000Z',
      'is_synced': 1,
      'is_deleted': 0,
      'updated_at': '2026-12-24T08:00:00.000Z',
    });

    await db.insert(LocalDatabase.dailyPlanTable, {
      'id': 'dp1',
      'day': '2026-12-24',
      'slot_index': 0,
      'task_id': 't1',
      'title': 'Active Task',
      'problem_key': '1900A',
      'source': 'auto',
      'is_done': 1,
      'is_synced': 1,
      'is_deleted': 0,
      'updated_at': '2026-12-24T08:00:00.000Z',
    });

    await db.insert(LocalDatabase.dailyStatsTable, {
      'day': '2026-12-24',
      'focus_minutes': 50,
      'solves': 1,
      'tasks_done': 1,
      'points': 100,
      'rating': 900,
      'is_work_day': 1,
      'froze': 0,
      'computed_at': '2026-12-24T08:15:00.000Z',
    });

    await db.insert(LocalDatabase.streakFreezesTable, {
      'week_key': '2026-W52',
      'used_on_day': '2026-12-22',
      'created_at': '2026-12-22T23:00:00.000Z',
    });

    await db.insert(LocalDatabase.unlocksTable, {
      'id': 'u1',
      'kind': 'theme_neon',
      'cost_points': 50,
      'unlocked_at': '2026-12-24T08:20:00.000Z',
      'is_synced': 1,
      'updated_at': '2026-12-24T08:20:00.000Z',
    });

    await db.insert(LocalDatabase.cfProblemsTable, {
      'problem_key': '1900A',
      'name': 'Cover in Water',
      'rating': 800,
      'tags': '["greedy"]',
      'updated_at': '2026-12-24T08:00:00.000Z',
    });

    await db.insert(LocalDatabase.cfSubmissionsTable, {
      'id': 42,
      'problem_key': '1900A',
      'verdict': 'OK',
      'submitted_at': '2026-12-24T07:59:00.000Z',
      'rating': 800,
      'tags': '["greedy"]',
      'updated_at': '2026-12-24T08:00:00.000Z',
    });
  }

  group('BackupCoordinator', () {
    test('exportAllToJson excludes soft-deleted rows and strips is_synced', () async {
      final db = await localDb.database;
      await seedAllTables(db);

      final exported = await coordinator.exportAllToJson(
        exportedAt: DateTime.utc(2026, 12, 24, 9, 0),
      );
      final map = jsonDecode(exported) as Map<String, dynamic>;

      expect(map['tasks'], hasLength(1));
      expect((map['tasks'] as List).first, isNot(contains('is_synced')));
      expect(map['focus_sessions'], hasLength(1));
      expect(
        (map['focus_sessions'] as List).first,
        isNot(contains('is_synced')),
      );
      expect(map['proof_events'], hasLength(1));
      expect((map['proof_events'] as List).first, isNot(contains('is_synced')));
      expect(map['daily_plan'], hasLength(1));
      expect((map['daily_plan'] as List).first, isNot(contains('is_synced')));
      expect(map['daily_stats'], hasLength(1));
      expect(map['streak_freezes'], hasLength(1));
      expect(map['unlocks'], hasLength(1));
      expect((map['unlocks'] as List).first, isNot(contains('is_synced')));
      expect(map['cf_problems'], hasLength(1));
      expect(map['cf_submissions'], hasLength(1));
    });

    test('restoreFromJson replace clears existing rows and resets is_synced to 0', () async {
      final db = await localDb.database;
      await seedAllTables(db);

      final exported = await coordinator.exportAllToJson();

      // Add an extra local row that should be wiped by replace.
      await db.insert(
        LocalDatabase.tasksTable,
        TaskModel(
          id: 't-extra',
          title: 'Extra Local Task',
          isSynced: true,
          updatedAt: DateTime.utc(2026, 12, 25),
        ).toMap(),
      );
      await db.insert(LocalDatabase.dailyStatsTable, {
        'day': '2026-12-25',
        'computed_at': '2026-12-25T00:00:00.000Z',
      });

      final result = await coordinator.restoreFromJson(
        exported,
        mode: ImportMode.replace,
      );

      expect(result.tasks, 1);
      expect(result.focusSessions, 1);
      expect(result.proofEvents, 1);
      expect(result.dailyPlan, 1);
      expect(result.dailyStats, 1);
      expect(result.streakFreezes, 1);
      expect(result.unlocks, 1);
      expect(result.cfProblems, 1);
      expect(result.cfSubmissions, 1);
      expect(result.totalRestored, 9);

      final tasks = await db.query(LocalDatabase.tasksTable);
      expect(tasks, hasLength(1));
      expect(tasks.first['id'], 't1');
      expect(tasks.first['is_synced'], 0);
      expect(tasks.first['reminder_minutes'], 30);

      for (final table in [
        LocalDatabase.focusSessionsTable,
        LocalDatabase.proofEventsTable,
        LocalDatabase.dailyPlanTable,
        LocalDatabase.unlocksTable,
      ]) {
        final rows = await db.query(table);
        expect(rows, hasLength(1));
        expect(rows.first['is_synced'], 0, reason: '$table must reset is_synced');
      }

      final stats = await db.query(LocalDatabase.dailyStatsTable);
      expect(stats, hasLength(1));
      expect(stats.first['day'], '2026-12-24');
    });

    test('restoreFromJson merge applies LWW and resets is_synced on restored rows', () async {
      final db = await localDb.database;
      await seedAllTables(db);

      final backupJson = jsonEncode({
        'kind': 'keystone-backup',
        'version': 3,
        'tasks': [
          // Newer update on t1, uncompleted in backup -> must keep completed history.
          {
            'id': 't1',
            'title': 'Updated Title',
            'is_completed': false,
            'updated_at': '2026-12-24T12:00:00.000Z',
          },
          // Brand new task.
          {
            'id': 't2',
            'title': 'Merged Task',
            'updated_at': '2026-12-24T12:00:00.000Z',
          },
        ],
        'focus_sessions': [
          // Older than existing fs1 (07:50) -> must NOT overwrite.
          {
            'id': 'fs1',
            'started_at': '2026-12-24T07:00:00.000Z',
            'actual_minutes': 5,
            'updated_at': '2026-12-24T07:10:00.000Z',
          },
          // Newer session -> must insert with is_synced = 0.
          {
            'id': 'fs2',
            'started_at': '2026-12-24T10:00:00.000Z',
            'actual_minutes': 45,
            'is_synced': 1,
            'updated_at': '2026-12-24T10:45:00.000Z',
          },
        ],
      });

      final result = await coordinator.restoreFromJson(
        backupJson,
        mode: ImportMode.merge,
      );

      expect(result.tasks, 2);
      expect(result.focusSessions, 1);

      final t1 = (await db.query(
        LocalDatabase.tasksTable,
        where: 'id = ?',
        whereArgs: ['t1'],
      )).single;
      expect(t1['title'], 'Updated Title');
      expect(t1['is_completed'], 1);
      expect(t1['is_synced'], 0);

      final fs1 = (await db.query(
        LocalDatabase.focusSessionsTable,
        where: 'id = ?',
        whereArgs: ['fs1'],
      )).single;
      expect(fs1['actual_minutes'], 50);
      expect(fs1['is_synced'], 1);

      final fs2 = (await db.query(
        LocalDatabase.focusSessionsTable,
        where: 'id = ?',
        whereArgs: ['fs2'],
      )).single;
      expect(fs2['actual_minutes'], 45);
      expect(fs2['is_synced'], 0);
    });

    test('restoreFromJson rolls back atomically on malformed companion row', () async {
      final db = await localDb.database;
      await seedAllTables(db);

      final malformedBackup = jsonEncode({
        'kind': 'keystone-backup',
        'version': 3,
        'tasks': [
          {
            'id': 't-new',
            'title': 'Should Roll Back',
            'updated_at': '2026-12-25T00:00:00.000Z',
          },
        ],
        'focus_sessions': [
          // Missing NOT NULL columns: started_at, updated_at
          {'id': 'fs-bad'},
        ],
      });

      await expectLater(
        () => coordinator.restoreFromJson(
          malformedBackup,
          mode: ImportMode.replace,
        ),
        throwsA(isA<DatabaseException>()),
      );

      final tasks = await db.query(LocalDatabase.tasksTable);
      expect(tasks, hasLength(2));
      expect(tasks.any((r) => r['id'] == 't1'), isTrue);
      expect(tasks.any((r) => r['id'] == 't-new'), isFalse);

      final sessions = await db.query(LocalDatabase.focusSessionsTable);
      expect(sessions, hasLength(2));
      expect(sessions.any((r) => r['id'] == 'fs1'), isTrue);
    });

    test('restoreFromJson merge delegates companion upserts to injected callback', () async {
      final calls = <String>[];
      final customCoordinator = BackupCoordinator(
        localDatabase: localDb,
        upsertRows: (txn, tableName, primaryKey, versionColumn, rows) async {
          calls.add('$tableName:$primaryKey:$versionColumn:${rows.length}');
          return rows.length;
        },
      );

      final backupJson = jsonEncode({
        'kind': 'keystone-backup',
        'version': 3,
        'tasks': [],
        'daily_stats': [
          {'day': '2026-12-24', 'computed_at': '2026-12-24T09:00:00.000Z'},
        ],
      });

      final result = await customCoordinator.restoreFromJson(
        backupJson,
        mode: ImportMode.merge,
      );

      expect(result.dailyStats, 1);
      expect(calls, ['daily_stats:day:computed_at:1']);
    });

    test('export excludes running focus sessions and restore skips them & filters unknown columns', () async {
      final db = await localDb.database;
      await seedAllTables(db);
      await db.insert(LocalDatabase.focusSessionsTable, {
        'id': 'fs-running',
        'started_at': '2026-12-24T10:00:00.000Z',
        'status': 'running',
        'is_synced': 0,
        'is_deleted': 0,
        'updated_at': '2026-12-24T10:00:00.000Z',
      });
      await db.insert(LocalDatabase.settingsTable, {
        'key': 'last_sync_at',
        'value': '2026-12-24T09:00:00.000Z',
      });
      await db.insert(LocalDatabase.settingsTable, {
        'key': 'sync.cursor.tasks',
        'value': '2026-12-24T09:00:00.000Z',
      });

      final exported = await coordinator.exportAllToJson();
      final map = jsonDecode(exported) as Map<String, dynamic>;
      final exportedSessions = map['focus_sessions'] as List;
      expect(exportedSessions.any((s) => s['id'] == 'fs-running'), isFalse);

      // Inject an unknown column and a running session into a backup payload.
      final backupJson = jsonEncode({
        'kind': 'keystone-backup',
        'version': 3,
        'tasks': [],
        'focus_sessions': [
          {
            'id': 'fs-imp-running',
            'started_at': '2026-12-24T11:00:00.000Z',
            'status': 'running',
            'updated_at': '2026-12-24T11:00:00.000Z',
          },
          {
            'id': 'fs-imp-done',
            'started_at': '2026-12-24T12:00:00.000Z',
            'ended_at': '2026-12-24T12:25:00.000Z',
            'status': 'completed',
            'actual_minutes': 25,
            'future_unknown_col': 'ignored',
            'updated_at': '2026-12-24T12:25:00.000Z',
          },
        ],
      });

      final mergeResult = await coordinator.restoreFromJson(
        backupJson,
        mode: ImportMode.merge,
      );
      expect(mergeResult.focusSessions, 1);

      final replaceResult = await coordinator.restoreFromJson(
        backupJson,
        mode: ImportMode.replace,
      );
      expect(replaceResult.focusSessions, 1);

      final remainingCursors = await db.query(
        LocalDatabase.settingsTable,
        where: "key = 'last_sync_at' OR key LIKE 'sync.cursor.%'",
      );
      expect(remainingCursors, isEmpty);
    });
  });
}
