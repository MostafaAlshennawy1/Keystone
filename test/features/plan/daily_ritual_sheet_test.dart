import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/core/di/injection_container.dart';
import 'package:syncpulse/core/theme/app_theme.dart';
import 'package:syncpulse/features/plan/presentation/widgets/daily_ritual_sheet.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';

void main() {
  late LocalDatabase localDb;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    localDb = LocalDatabase(
      databaseFactoryOverride: databaseFactoryFfi,
      databasePathOverride: inMemoryDatabasePath,
    );
    await localDb.database;
    if (sl.isRegistered<LocalDatabase>()) {
      await sl.unregister<LocalDatabase>();
    }
    sl.registerSingleton<LocalDatabase>(localDb);
  });

  tearDown(() async {
    if (sl.isRegistered<LocalDatabase>()) {
      await sl.unregister<LocalDatabase>();
    }
    await localDb.close();
  });

  TaskEntity makeTask({
    required String id,
    required String title,
    bool isCompleted = false,
    DateTime? completedAt,
  }) {
    return TaskEntity(
      id: id,
      title: title,
      isCompleted: isCompleted,
      completedAt: completedAt,
      updatedAt: DateTime(2026, 12, 27, 9, 0),
    );
  }

  Widget wrap(Widget child) {
    return MaterialApp(
      theme: AppTheme.darkTheme,
      home: Scaffold(body: child),
    );
  }

  testWidgets('Morning ritual shows open tasks, over-goal warning, and assigns task',
      (tester) async {
    final assigned = <TaskEntity>[];
    final tasks = [
      makeTask(id: 't1', title: 'Write DP solution'),
      makeTask(id: 't2', title: 'Review PR comments'),
      makeTask(id: 't3', title: 'Refactor cache layer'),
    ];

    await tester.pumpWidget(
      wrap(
        DailyRitualSheet(
          mode: RitualMode.morning,
          tasks: tasks,
          focusedMinutesToday: 0,
          dailyGoalMinutes: 100, // 3 * 50m = 150m > 100m
          onAssignTopTask: assigned.add,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('MORNING RITUAL'), findsOneWidget);
    expect(find.byKey(const Key('ritual_over_goal_warning')), findsOneWidget);
    expect(find.text('Write DP solution'), findsOneWidget);
    expect(find.text('Review PR comments'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ritual_assign_t1')));
    await tester.pumpAndSettle();

    expect(assigned.map((t) => t.id), ['t1']);
    expect(find.text('ADDED'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ritual_morning_done_button')));
    await tester.pump();
    await tester.runAsync(() async {
      String? savedMorningDate;
      for (var i = 0; i < 20; i++) {
        savedMorningDate = await localDb.getSetting(
          DailyRitualSheet.lastMorningDateSettingKey,
        );
        if (savedMorningDate != null) break;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(savedMorningDate, isNotNull);
      expect(savedMorningDate, isNotEmpty);
    });
  });

  testWidgets('Evening ritual summarizes progress and persists reflection note',
      (tester) async {
    final now = DateTime.now();
    final tasks = [
      makeTask(
        id: 't1',
        title: 'Finish graph lecture',
        isCompleted: true,
        completedAt: now,
      ),
      makeTask(
        id: 't2',
        title: 'Submit lab report',
        isCompleted: true,
        completedAt: now,
      ),
      makeTask(id: 't3', title: 'Open backlog item', isCompleted: false),
    ];

    await tester.pumpWidget(
      wrap(
        DailyRitualSheet(
          mode: RitualMode.evening,
          tasks: tasks,
          focusedMinutesToday: 95,
          dailyGoalMinutes: 120,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('EVENING RITUAL'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('95m'), findsOneWidget);
    expect(find.text('Finish graph lecture'), findsOneWidget);
    expect(find.text('Submit lab report'), findsOneWidget);
    expect(find.text('Open backlog item'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('ritual_reflection_field')),
      'Strong focus in the morning block.',
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('ritual_evening_done_button')));
      String? savedNote;
      String? savedEveningDate;
      for (var i = 0; i < 20; i++) {
        savedNote = await localDb.getSetting(
          DailyRitualSheet.lastNoteSettingKey,
        );
        savedEveningDate = await localDb.getSetting(
          DailyRitualSheet.lastEveningDateSettingKey,
        );
        if (savedNote != null && savedEveningDate != null) break;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      expect(savedNote, 'Strong focus in the morning block.');
      expect(savedEveningDate, isNotNull);
      expect(savedEveningDate, isNotEmpty);
    });
  });
}
