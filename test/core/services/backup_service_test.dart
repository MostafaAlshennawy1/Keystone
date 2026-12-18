import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/core/services/backup_service.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';

void main() {
  const backupService = BackupService();

  group('BackupService', () {
    test('exportTasksToJson excludes soft-deleted tasks and sets version 2',
        () async {
      final now = DateTime.utc(2026, 3, 1, 10, 0);
      final tasks = [
        TaskEntity(
          id: 'task-1',
          title: 'Active task',
          priority: TaskPriority.high,
          isSynced: true,
          updatedAt: now,
          category: TaskCategory.work,
          recurrence: TaskRecurrence.weekly,
          subtasks: const [SubTask(id: 'sub-1', title: 'Step 1', isCompleted: true)],
          reminderMinutes: 15,
        ),
        TaskEntity(
          id: 'task-2',
          title: 'Deleted task',
          isDeleted: true,
          updatedAt: now,
        ),
      ];

      final rawJson = await backupService.exportTasksToJson(tasks);
      final decoded = jsonDecode(rawJson) as Map<String, dynamic>;

      expect(decoded['version'], 2);
      expect(decoded['exportedAt'], isA<String>());

      final exportedTasks = decoded['tasks'] as List<dynamic>;
      expect(exportedTasks, hasLength(1));
      expect((exportedTasks.first as Map<String, dynamic>)['id'], 'task-1');
    });

    test('parseTasksFromJson parses exported tasks and resets isSynced to false',
        () async {
      final now = DateTime.utc(2026, 3, 1, 10, 0);
      final original = TaskEntity(
        id: 'task-1',
        title: 'Exported task',
        description: 'Details',
        priority: TaskPriority.high,
        dueDate: DateTime.utc(2026, 3, 2, 9, 0),
        isCompleted: true,
        isSynced: true,
        updatedAt: now,
        category: TaskCategory.study,
        recurrence: TaskRecurrence.daily,
        subtasks: const [SubTask(id: 's1', title: 'Read', isCompleted: true)],
        reminderMinutes: 30,
        completedAt: now,
      );

      final rawJson = await backupService.exportTasksToJson([original]);
      final parsed = await backupService.parseTasksFromJson(rawJson);

      expect(parsed, hasLength(1));
      final model = parsed.first;
      expect(model.id, original.id);
      expect(model.title, original.title);
      expect(model.description, original.description);
      expect(model.priority, original.priority);
      expect(model.dueDate, original.dueDate);
      expect(model.isCompleted, isTrue);
      expect(model.isSynced, isFalse);
      expect(model.category, TaskCategory.study);
      expect(model.recurrence, TaskRecurrence.daily);
      expect(model.subtasks, original.subtasks);
      expect(model.reminderMinutes, 30);
      expect(model.completedAt, original.completedAt);
    });

    test('parseTasksFromJson throws FormatException on malformed or invalid JSON',
        () async {
      expect(
        () async => await backupService.parseTasksFromJson('   '),
        throwsFormatException,
      );
      expect(
        () async => await backupService.parseTasksFromJson('{not valid json'),
        throwsFormatException,
      );
      expect(
        () async => await backupService.parseTasksFromJson('{"version": 2}'),
        throwsFormatException,
      );
    });
  });
}
