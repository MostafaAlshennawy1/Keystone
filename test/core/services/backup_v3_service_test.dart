import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/core/services/backup_v3_service.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';

void main() {
  const service = BackupV3Service();

  group('BackupV3Service', () {
    test('round-trips v3 backup across tasks and all 8 companion tables', () {
      final exportedAt = DateTime.utc(2026, 12, 24, 9, 0);
      final task = TaskEntity(
        id: 't1',
        title: 'Solve DP problem',
        description: 'AtCoder DP contest',
        priority: TaskPriority.high,
        dueDate: DateTime.utc(2026, 12, 25),
        isCompleted: true,
        isSynced: true,
        updatedAt: DateTime.utc(2026, 12, 24, 8, 30),
        category: TaskCategory.study,
        recurrence: TaskRecurrence.none,
        subtasks: const [SubTask(id: 's1', title: 'Read editorial', isCompleted: true)],
        reminderMinutes: 15,
        completedAt: DateTime.utc(2026, 12, 24, 8, 25),
      );
      final deletedTask = TaskEntity(
        id: 't-del',
        title: 'Deleted',
        isDeleted: true,
        updatedAt: DateTime.utc(2026, 12, 24, 8, 0),
      );

      final focusSessions = [
        {
          'id': 'fs1',
          'task_id': 't1',
          'started_at': '2026-12-24T07:00:00.000Z',
          'ended_at': '2026-12-24T07:50:00.000Z',
          'planned_minutes': 50,
          'actual_minutes': 50,
          'status': 'completed',
          'kind': 'focus',
          'is_deleted': 0,
          'updated_at': '2026-12-24T07:50:00.000Z',
        },
      ];
      final proofEvents = [
        {
          'id': 'pe1',
          'kind': 'cf_solve',
          'problem_key': '1900A',
          'rating': 1200,
          'tags': '["greedy"]',
          'occurred_at': '2026-12-24T08:00:00.000Z',
          'is_deleted': 0,
          'updated_at': '2026-12-24T08:00:00.000Z',
        },
      ];
      final dailyPlan = [
        {
          'id': 'dp1',
          'day': '2026-12-24',
          'slot_index': 0,
          'task_id': 't1',
          'title': 'Solve DP problem',
          'problem_key': '1900A',
          'source': 'auto',
          'carried_from': null,
          'is_done': 1,
          'is_deleted': 0,
          'updated_at': '2026-12-24T08:30:00.000Z',
        },
      ];
      final dailyStats = [
        {
          'day': '2026-12-24',
          'focus_minutes': 50,
          'solves': 1,
          'tasks_done': 1,
          'points': 100,
          'rating': 950,
          'is_work_day': 1,
          'froze': 0,
          'computed_at': '2026-12-24T08:45:00.000Z',
        },
      ];
      final streakFreezes = [
        {
          'week_key': '2026-W52',
          'used_on_day': '2026-12-22',
          'created_at': '2026-12-22T23:59:00.000Z',
        },
      ];
      final unlocks = [
        {
          'id': 'u1',
          'kind': 'theme_neon',
          'cost_points': 50,
          'unlocked_at': '2026-12-24T08:40:00.000Z',
          'expires_at': null,
          'updated_at': '2026-12-24T08:40:00.000Z',
        },
      ];
      final cfProblems = [
        {
          'problem_key': '1900A',
          'name': 'Cover in Water',
          'rating': 800,
          'tags': '["constructive algorithms","greedy"]',
          'updated_at': '2026-12-24T08:00:00.000Z',
        },
      ];
      final cfSubmissions = [
        {
          'id': 123456,
          'problem_key': '1900A',
          'verdict': 'OK',
          'submitted_at': '2026-12-24T07:59:00.000Z',
          'rating': 800,
          'tags': '["greedy"]',
          'updated_at': '2026-12-24T08:00:00.000Z',
        },
      ];

      final rawJson = service.exportV3(
        tasks: [task, deletedTask],
        focusSessions: focusSessions,
        proofEvents: proofEvents,
        dailyPlan: dailyPlan,
        dailyStats: dailyStats,
        streakFreezes: streakFreezes,
        unlocks: unlocks,
        cfProblems: cfProblems,
        cfSubmissions: cfSubmissions,
        exportedAt: exportedAt,
      );

      final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
      expect(decoded['kind'], BackupV3Service.backupKind);
      expect(decoded['version'], BackupV3Service.currentVersion);
      expect(decoded['daily_plan'], hasLength(1));
      expect(decoded['daily_stats'], hasLength(1));
      expect(decoded['streak_freezes'], hasLength(1));
      expect(decoded['cf_problems'], hasLength(1));
      expect(decoded['cf_submissions'], hasLength(1));

      final parsed = service.parse(rawJson);
      expect(parsed.version, 3);
      expect(parsed.exportedAt, exportedAt);
      expect(parsed.tasks, hasLength(1));
      expect(parsed.tasks.first.id, 't1');
      expect(parsed.tasks.first.isSynced, isFalse);
      expect(parsed.tasks.first.subtasks.single.title, 'Read editorial');
      expect(parsed.focusSessions, focusSessions);
      expect(parsed.proofEvents, proofEvents);
      expect(parsed.dailyPlan, dailyPlan);
      expect(parsed.dailyStats, dailyStats);
      expect(parsed.streakFreezes, streakFreezes);
      expect(parsed.unlocks, unlocks);
      expect(parsed.cfProblems, cfProblems);
      expect(parsed.cfSubmissions, cfSubmissions);
    });

    test('parses v2 object and earlier v3 backups with missing companion keys', () {
      final v2Json = jsonEncode({
        'version': 2,
        'exported_at': '2026-12-01T00:00:00Z',
        'tasks': [
          {
            'id': 'legacy-1',
            'title': 'Legacy Task',
            'priority': 1,
            'updated_at': '2026-12-01T00:00:00Z',
          },
        ],
      });

      final parsedV2 = service.parse(v2Json);
      expect(parsedV2.version, 2);
      expect(parsedV2.tasks, hasLength(1));
      expect(parsedV2.tasks.first.isSynced, isFalse);
      expect(parsedV2.focusSessions, isEmpty);
      expect(parsedV2.proofEvents, isEmpty);
      expect(parsedV2.dailyPlan, isEmpty);
      expect(parsedV2.dailyStats, isEmpty);
      expect(parsedV2.streakFreezes, isEmpty);
      expect(parsedV2.unlocks, isEmpty);
      expect(parsedV2.cfProblems, isEmpty);
      expect(parsedV2.cfSubmissions, isEmpty);

      final earlyV3Json = jsonEncode({
        'kind': 'keystone-backup',
        'version': 3,
        'tasks': [],
        'focus_sessions': [
          {'id': 'fs-old', 'started_at': '2026-12-01T00:00:00Z', 'updated_at': '2026-12-01T00:00:00Z'},
        ],
      });
      final parsedEarlyV3 = service.parse(earlyV3Json);
      expect(parsedEarlyV3.version, 3);
      expect(parsedEarlyV3.focusSessions, hasLength(1));
      expect(parsedEarlyV3.dailyPlan, isEmpty);
      expect(parsedEarlyV3.dailyStats, isEmpty);
      expect(parsedEarlyV3.streakFreezes, isEmpty);
      expect(parsedEarlyV3.cfProblems, isEmpty);
      expect(parsedEarlyV3.cfSubmissions, isEmpty);
    });

    test('parses raw task array as v2 backup', () {
      final rawArray = jsonEncode([
        {
          'id': 'arr-1',
          'title': 'Array Task',
          'updated_at': '2026-12-01T00:00:00Z',
        },
      ]);

      final parsed = service.parse(rawArray);
      expect(parsed.version, 2);
      expect(parsed.tasks.single.id, 'arr-1');
      expect(parsed.tasks.single.isSynced, isFalse);
      expect(parsed.dailyPlan, isEmpty);
    });

    test('mergeTasks preserves completed history and resets isSynced', () {
      final existing = [
        TaskEntity(
          id: 't1',
          title: 'Old Title',
          isCompleted: true,
          isSynced: true,
          completedAt: DateTime.utc(2026, 12, 20),
          updatedAt: DateTime.utc(2026, 12, 20),
        ),
      ];
      final incoming = [
        TaskEntity(
          id: 't1',
          title: 'Newer Title',
          isCompleted: false,
          isSynced: true,
          updatedAt: DateTime.utc(2026, 12, 24),
        ),
      ];

      final merged = service.mergeTasks(existing, incoming, ImportMode.merge);
      expect(merged, hasLength(1));
      expect(merged.first.title, 'Newer Title');
      expect(merged.first.isCompleted, isTrue);
      expect(merged.first.completedAt, DateTime.utc(2026, 12, 20));
      expect(merged.first.isSynced, isFalse);
    });
  });
}
