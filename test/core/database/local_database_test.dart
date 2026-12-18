import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/features/tasks/data/models/task_model.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';

void main() {
  late LocalDatabase localDatabase;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() {
    localDatabase = LocalDatabase(
      databaseFactoryOverride: databaseFactoryFfi,
      databasePathOverride: inMemoryDatabasePath,
    );
  });

  tearDown(() async {
    await localDatabase.close();
  });

  group('LocalDatabase', () {
    test(
      'concurrent database getters return the identical Database instance and execute queries cleanly',
      () async {
        final results = await Future.wait([
          localDatabase.database,
          localDatabase.database,
          localDatabase.database,
        ]);

        expect(results, hasLength(3));
        expect(identical(results[0], results[1]), isTrue);
        expect(identical(results[1], results[2]), isTrue);
        expect(results.first.isOpen, isTrue);

        final db = results.first;
        final tables = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
          [LocalDatabase.tasksTable],
        );
        expect(tables, hasLength(1));
        expect(tables.first['name'], LocalDatabase.tasksTable);

        await db.insert(LocalDatabase.tasksTable, {
          'id': 'db-test-1',
          'title': 'Verify singleton DB open',
          'priority': 1,
          'is_completed': 0,
          'is_synced': 0,
          'is_deleted': 0,
          'updated_at': DateTime.utc(2026, 1, 1).toIso8601String(),
        });

        final rows = await db.query(
          LocalDatabase.tasksTable,
          where: 'id = ?',
          whereArgs: ['db-test-1'],
        );
        expect(rows, hasLength(1));
        expect(rows.first['title'], 'Verify singleton DB open');
      },
    );

    test('setSetting and getSetting persist and retrieve theme_mode',
        () async {
      await localDatabase.setSetting('theme_mode', 'dark');
      final value = await localDatabase.getSetting('theme_mode');
      expect(value, 'dark');
    });

    test('TaskModel round-trips v2 fields through SQLite tasks table',
        () async {
      final db = await localDatabase.database;
      final completedAt = DateTime.utc(2026, 3, 15, 14, 30);
      final updatedAt = DateTime.utc(2026, 3, 15, 14, 35);
      final model = TaskModel(
        id: 'v2-task-1',
        title: 'V2 Round-trip',
        description: 'Check all v2 columns',
        priority: TaskPriority.high,
        dueDate: DateTime.utc(2026, 3, 16, 9, 0),
        isCompleted: true,
        isSynced: false,
        isDeleted: false,
        updatedAt: updatedAt,
        category: TaskCategory.study,
        recurrence: TaskRecurrence.weekly,
        subtasks: const [
          SubTask(id: 'sub-a', title: 'Part A', isCompleted: true),
          SubTask(id: 'sub-b', title: 'Part B', isCompleted: false),
        ],
        reminderMinutes: 45,
        completedAt: completedAt,
      );

      await db.insert(LocalDatabase.tasksTable, model.toMap());
      final rows = await db.query(
        LocalDatabase.tasksTable,
        where: 'id = ?',
        whereArgs: [model.id],
      );

      expect(rows, hasLength(1));
      final restored = TaskModel.fromMap(rows.first);
      expect(restored.subtasks, model.subtasks);
      expect(restored.category, TaskCategory.study);
      expect(restored.recurrence, TaskRecurrence.weekly);
      expect(restored.reminderMinutes, 45);
      expect(restored.completedAt, completedAt);
      expect(restored, equals(model));
    });
  });
}
