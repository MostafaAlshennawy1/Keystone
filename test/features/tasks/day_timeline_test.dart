import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/core/theme/app_theme.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';
import 'package:syncpulse/features/tasks/domain/task_schedule_helper.dart';
import 'package:syncpulse/features/tasks/presentation/widgets/day_timeline_view.dart';
import 'package:syncpulse/features/tasks/presentation/widgets/quick_reschedule_sheet.dart';

TaskEntity _task({
  required String id,
  required String title,
  DateTime? dueDate,
  TaskPriority priority = TaskPriority.medium,
  bool isCompleted = false,
  bool isDeleted = false,
  DateTime? completedAt,
  DateTime? updatedAt,
}) {
  return TaskEntity(
    id: id,
    title: title,
    dueDate: dueDate,
    priority: priority,
    isCompleted: isCompleted,
    isDeleted: isDeleted,
    completedAt: completedAt,
    updatedAt: updatedAt ?? DateTime(2026, 12, 24, 8, 0),
  );
}

void main() {
  final day = DateTime(2026, 12, 24);

  group('findTimeConflicts', () {
    test('groups active timed tasks colliding on exact local minute', () {
      final t1 = _task(id: '1', title: 'Standup', dueDate: DateTime(2026, 12, 24, 9, 30));
      final t2 = _task(id: '2', title: 'Sync', dueDate: DateTime(2026, 12, 24, 9, 30));
      final t3 = _task(id: '3', title: 'Solo', dueDate: DateTime(2026, 12, 24, 11, 0));
      final completed = _task(
        id: '4',
        title: 'Done',
        dueDate: DateTime(2026, 12, 24, 9, 30),
        isCompleted: true,
      );
      final deleted = _task(
        id: '5',
        title: 'Deleted',
        dueDate: DateTime(2026, 12, 24, 9, 30),
        isDeleted: true,
      );
      final untimed = _task(id: '6', title: 'Untimed', dueDate: DateTime(2026, 12, 24));

      final conflicts = findTimeConflicts([t1, t2, t3, completed, deleted, untimed]);

      expect(conflicts.keys, ['2026-12-24 09:30']);
      expect(conflicts['2026-12-24 09:30']!.map((t) => t.id), ['1', '2']);
    });
  });

  group('suggestConflictFix', () {
    test('advances in 30-minute steps past occupied minute keys', () {
      final task = _task(id: '1', title: 'Call', dueDate: DateTime(2026, 12, 24, 9, 30));
      final occupied = {
        '2026-12-24 09:30',
        '2026-12-24 10:00',
      };

      final suggested = suggestConflictFix(task, occupied);

      expect(suggested, DateTime(2026, 12, 24, 10, 30));
    });
  });

  group('tasksForDayOrdered', () {
    test('orders timed tasks chronologically and untimed by manual order then priority', () {
      final lateTimed = _task(
        id: 'timed-late',
        title: 'Late',
        dueDate: DateTime(2026, 12, 24, 15, 0),
      );
      final earlyTimed = _task(
        id: 'timed-early',
        title: 'Early',
        dueDate: DateTime(2026, 12, 24, 9, 0),
      );
      final untimedHigh = _task(
        id: 'u-high',
        title: 'High untimed',
        dueDate: DateTime(2026, 12, 24),
        priority: TaskPriority.high,
      );
      final untimedLowManual = _task(
        id: 'u-manual',
        title: 'Manual first',
        dueDate: DateTime(2026, 12, 24),
        priority: TaskPriority.low,
      );
      final completedToday = _task(
        id: 'done-today',
        title: 'Completed today',
        dueDate: DateTime(2026, 12, 23),
        isCompleted: true,
        completedAt: DateTime(2026, 12, 24, 10, 0),
        priority: TaskPriority.medium,
      );
      final otherDay = _task(
        id: 'other',
        title: 'Tomorrow',
        dueDate: DateTime(2026, 12, 25, 9, 0),
      );
      final deleted = _task(
        id: 'deleted',
        title: 'Deleted',
        dueDate: DateTime(2026, 12, 24, 8, 0),
        isDeleted: true,
      );

      final ordered = tasksForDayOrdered(
        [
          lateTimed,
          earlyTimed,
          untimedHigh,
          untimedLowManual,
          completedToday,
          otherDay,
          deleted,
        ],
        day,
        manualOrderIds: ['u-manual'],
      );

      expect(
        ordered.map((t) => t.id).toList(),
        ['timed-early', 'timed-late', 'u-manual', 'u-high', 'done-today'],
      );
    });
  });

  group('DayTimelineView', () {
    testWidgets('shows conflict banner and triggers Fix (+30m)', (tester) async {
      final t1 = _task(id: '1', title: 'Design review', dueDate: DateTime(2026, 12, 24, 9, 30));
      final t2 = _task(id: '2', title: 'Backend sync', dueDate: DateTime(2026, 12, 24, 9, 30));
      final untimed = _task(id: '3', title: 'Write notes', dueDate: DateTime(2026, 12, 24));

      TaskEntity? fixedTask;
      DateTime? fixedDue;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: DayTimelineView(
                tasks: [t1, t2, untimed],
                selectedDay: day,
                onTapTask: (_) {},
                onToggleTask: (_) {},
                onQuickReschedule: (_) {},
                onFixConflict: (task, newDue) {
                  fixedTask = task;
                  fixedDue = newDue;
                },
              ),
            ),
          ),
        ),
      );

      expect(find.text('Time conflict'), findsOneWidget);
      expect(find.text('2 tasks overlap at 09:30'), findsOneWidget);
      expect(find.text('Fix (+30m)'), findsOneWidget);
      expect(find.text('UNTIMED'), findsOneWidget);
      expect(find.text('Write notes'), findsOneWidget);

      await tester.tap(find.text('Fix (+30m)'));
      await tester.pump();

      expect(fixedTask?.id, '2');
      expect(fixedDue, DateTime(2026, 12, 24, 10, 0));
    });

    testWidgets('renders empty state when no tasks match selected day', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: DayTimelineView(
              tasks: const [],
              selectedDay: day,
              onTapTask: (_) {},
              onToggleTask: (_) {},
              onQuickReschedule: (_) {},
            ),
          ),
        ),
      );

      expect(find.text('No tasks scheduled'), findsOneWidget);
    });
  });

  group('QuickRescheduleSheet', () {
    testWidgets('renders all chips and preserves time-of-day on move', (tester) async {
      final now = DateTime(2026, 12, 24, 10, 15);
      final task = _task(
        id: '1',
        title: 'Sprint demo',
        dueDate: DateTime(2026, 12, 24, 14, 30),
      );

      final results = <DateTime?>[];

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  ElevatedButton(
                    onPressed: () => QuickRescheduleSheet.show(
                      context,
                      task: task,
                      now: now,
                      onReschedule: results.add,
                    ),
                    child: const Text('Open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      for (final label in [
        'Today',
        'Tomorrow',
        'Next Week',
        '+1 hour',
        '+1 day',
        'Pick time',
        'Clear date',
      ]) {
        expect(find.text(label), findsOneWidget);
      }

      await tester.tap(find.text('Tomorrow'));
      await tester.pumpAndSettle();
      expect(results.last, DateTime(2026, 12, 25, 14, 30));

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+1 hour'));
      await tester.pumpAndSettle();
      expect(results.last, DateTime(2026, 12, 24, 15, 30));

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear date'));
      await tester.pumpAndSettle();
      expect(results.last, isNull);
    });
  });
}
