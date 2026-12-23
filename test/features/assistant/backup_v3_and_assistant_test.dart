import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/core/services/backup_v3_service.dart';
import 'package:syncpulse/features/assistant/data/assistant_repository.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';

void main() {
  const backupV3Service = BackupV3Service();

  group('BackupV3Service', () {
    test('exports and parses v3 payload roundtrip', () {
      final exportedAt = DateTime.utc(2026, 4, 1, 12, 0);
      final tasks = [
        TaskEntity(
          id: 't1',
          title: 'Active task',
          description: 'Desc',
          priority: TaskPriority.high,
          isCompleted: true,
          isSynced: true,
          updatedAt: exportedAt,
          completedAt: exportedAt,
        ),
        TaskEntity(
          id: 't2',
          title: 'Deleted task',
          isDeleted: true,
          updatedAt: exportedAt,
        ),
      ];
      const focusSessions = [
        {'id': 'fs-1', 'planned_minutes': 50},
      ];
      const proofEvents = [
        {'id': 'pe-1', 'kind': 'commit'},
      ];
      const unlocks = [
        {'id': 'ul-1', 'badge': 'first-week'},
      ];

      final jsonString = backupV3Service.exportV3(
        tasks: tasks,
        focusSessions: focusSessions,
        proofEvents: proofEvents,
        unlocks: unlocks,
        exportedAt: exportedAt,
      );

      final decoded = jsonDecode(jsonString) as Map<String, dynamic>;
      expect(decoded['kind'], 'keystone-backup');
      expect(decoded['version'], 3);
      expect(decoded['exported_at'], exportedAt.toIso8601String());

      final payload = backupV3Service.parse(jsonString);
      expect(payload.kind, 'keystone-backup');
      expect(payload.version, 3);
      expect(payload.exportedAt, exportedAt);
      expect(payload.tasks, hasLength(1));
      expect(payload.tasks.first.id, 't1');
      expect(payload.tasks.first.isSynced, isFalse);
      expect(payload.tasks.first.isCompleted, isTrue);
      expect(payload.focusSessions, equals(focusSessions));
      expect(payload.proofEvents, equals(proofEvents));
      expect(payload.unlocks, equals(unlocks));
    });

    test('parses backward-compatible v2 object and raw task list', () {
      final v2Json = jsonEncode({
        'version': 2,
        'exportedAt': '2026-03-01T08:00:00.000Z',
        'tasks': [
          {
            'id': 'legacy-1',
            'title': 'Legacy task',
            'updated_at': '2026-03-01T08:00:00.000Z',
          },
        ],
      });

      final fromV2 = backupV3Service.parse(v2Json);
      expect(fromV2.version, 2);
      expect(fromV2.tasks, hasLength(1));
      expect(fromV2.tasks.first.id, 'legacy-1');
      expect(fromV2.tasks.first.isSynced, isFalse);
      expect(fromV2.focusSessions, isEmpty);

      final rawListJson = jsonEncode([
        {
          'id': 'raw-1',
          'title': 'Raw task',
          'updated_at': '2026-03-01T08:00:00.000Z',
        },
      ]);

      final fromRaw = backupV3Service.parse(rawListJson);
      expect(fromRaw.tasks, hasLength(1));
      expect(fromRaw.tasks.first.id, 'raw-1');
      expect(fromRaw.tasks.first.isSynced, isFalse);
    });

    test('throws FormatException on empty or invalid backup JSON', () {
      expect(() => backupV3Service.parse('   '), throwsFormatException);
      expect(
        () => backupV3Service.parse('{"version": 3}'),
        throwsFormatException,
      );
    });

    test('mergeTasks uses LWW and never un-completes history on merge', () {
      final t1 = DateTime.utc(2026, 4, 1, 10, 0);
      final t2 = DateTime.utc(2026, 4, 1, 11, 0);
      final t3 = DateTime.utc(2026, 4, 1, 9, 0);

      final existing = [
        TaskEntity(
          id: 'task-completed',
          title: 'Old title',
          isCompleted: true,
          completedAt: t1,
          updatedAt: t1,
        ),
        TaskEntity(
          id: 'task-newer-local',
          title: 'Local newer',
          updatedAt: t2,
        ),
      ];

      final incoming = [
        TaskEntity(
          id: 'task-completed',
          title: 'New title',
          isCompleted: false,
          updatedAt: t2,
        ),
        TaskEntity(
          id: 'task-newer-local',
          title: 'Remote older',
          updatedAt: t3,
        ),
        TaskEntity(
          id: 'task-added',
          title: 'Added remotely',
          updatedAt: t1,
        ),
      ];

      final merged = backupV3Service.mergeTasks(
        existing,
        incoming,
        ImportMode.merge,
      );

      final byId = {for (final task in merged) task.id: task};
      expect(byId.keys, containsAll(['task-completed', 'task-newer-local', 'task-added']));
      expect(byId['task-completed']!.title, 'New title');
      expect(byId['task-completed']!.isCompleted, isTrue);
      expect(byId['task-completed']!.completedAt, t1);
      expect(byId['task-newer-local']!.title, 'Local newer');
      expect(byId['task-added']!.isSynced, isFalse);

      final replaced = backupV3Service.mergeTasks(
        existing,
        incoming,
        ImportMode.replace,
      );
      expect(replaced, hasLength(3));
      final replacedCompleted =
          replaced.firstWhere((t) => t.id == 'task-completed');
      expect(replacedCompleted.isCompleted, isFalse);
    });
  });

  group('AssistantRepository', () {
    test('generates sp_ token with 64 lowercase hex chars', () {
      final repo = AssistantRepository();
      final token1 = repo.generateRawToken();
      final token2 = repo.generateRawToken();

      expect(token1, matches(RegExp(r'^sp_[0-9a-f]{64}$')));
      expect(token2, matches(RegExp(r'^sp_[0-9a-f]{64}$')));
      expect(token1, isNot(equals(token2)));
    });

    test('default pure-Dart SHA-256 matches FIPS 180-4 test vector', () {
      expect(
        sha256Hex('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('createToken stores only hash via injectable hasher and revokes', () {
      final fixedTime = DateTime.utc(2026, 4, 2, 15, 30);
      final repo = AssistantRepository(
        hasher: (raw) => 'hashed:$raw',
        clock: () => fixedTime,
      );

      final generated = repo.createToken(label: '  CLI Assistant  ');
      expect(generated.rawToken, startsWith('sp_'));
      expect(generated.record.label, 'CLI Assistant');
      expect(generated.record.tokenHash, 'hashed:${generated.rawToken}');
      expect(generated.record.createdAt, fixedTime);
      expect(generated.record.isRevoked, isFalse);

      final json = generated.record.toJson();
      expect(json.containsValue(generated.rawToken), isFalse);
      expect(AssistantTokenRecord.fromJson(json), generated.record);

      final revoked = repo.revokeToken(generated.record);
      expect(revoked.isRevoked, isTrue);
      expect(revoked.revokedAt, fixedTime);
    });
  });
}
