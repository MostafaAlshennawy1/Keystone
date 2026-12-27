import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/features/progress/presentation/widgets/weekly_focus_card_sheet.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';
import 'package:syncpulse/features/tasks/presentation/widgets/weekly_insights_card.dart';

void main() {
  group('WeeklyFocusCardSheet', () {
    testWidgets('renders Keystone Weekly Card metrics and actions',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  WeeklyFocusCardSheet.show(
                    context,
                    weekLabel: 'Week 52',
                    totalMinutes: 375,
                    weeklyGoalMinutes: 600,
                    streakDays: 9,
                    completedTasks: 14,
                    activeThemeName: 'Obsidian',
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('KEYSTONE · WEEKLY CARD'), findsOneWidget);
      expect(find.text('WEEK 52'), findsOneWidget);
      expect(find.text('OBSIDIAN'), findsOneWidget);
      expect(find.text('6h 15m'), findsOneWidget);
      expect(find.text('of 10h weekly goal · 63%'), findsOneWidget);
      expect(find.text('9d'), findsOneWidget);
      expect(find.text('14'), findsOneWidget);
      expect(find.text('63%'), findsOneWidget);
      expect(find.text('Copy Summary'), findsOneWidget);
      expect(find.text('Download Card'), findsOneWidget);
      expect(find.byType(RepaintBoundary), findsWidgets);
    });

    testWidgets('Share Card button in WeeklyInsightsCard opens sheet',
        (tester) async {
      final now = DateTime.now();
      final dayKey =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      final tasks = [
        TaskEntity(
          id: 't1',
          title: 'Deep work block',
          isCompleted: true,
          completedAt: now,
          updatedAt: now,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: WeeklyInsightsCard(
                allTasks: tasks,
                dailyFocusMinutes: {dayKey: 90},
                weeklyGoalHours: 10,
                streakDays: 5,
                activeThemeName: 'Carbon',
              ),
            ),
          ),
        ),
      );

      expect(find.text('Share Card'), findsOneWidget);
      await tester.tap(find.text('Share Card'));
      await tester.pumpAndSettle();

      final sheet = find.byType(WeeklyFocusCardSheet);
      expect(sheet, findsOneWidget);
      expect(
        find.descendant(of: sheet, matching: find.text('KEYSTONE · WEEKLY CARD')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.text('1h 30m')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.text('5d')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.text('1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.text('CARBON')),
        findsOneWidget,
      );
    });
  });
}
