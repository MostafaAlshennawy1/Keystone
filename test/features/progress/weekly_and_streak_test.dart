import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/features/progress/domain/progress_rules.dart';
import 'package:syncpulse/features/progress/presentation/widgets/streak_history_sheet.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';
import 'package:syncpulse/features/tasks/presentation/widgets/weekly_insights_card.dart';

String _fmt(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

void main() {
  group('WeeklyInsightsCard', () {
    testWidgets('displays real focus summary matching dailyFocusMinutes',
        (tester) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final monday =
          today.subtract(Duration(days: (today.weekday - DateTime.monday + 7) % 7));
      final tuesday = monday.add(const Duration(days: 1));

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: WeeklyInsightsCard(
              allTasks: const <TaskEntity>[],
              dailyFocusMinutes: {
                _fmt(monday): 120,
                _fmt(tuesday): 90,
              },
              weeklyGoalHours: 35,
              weekStartDay: DateTime.monday,
            ),
          ),
        ),
      );

      expect(find.text('3h 30m of 35h · 10%'), findsOneWidget);
      expect(find.text('2 active days recorded this week.'), findsOneWidget);
    });

    testWidgets('shows zero state when no focus minutes or tasks exist',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(
            body: WeeklyInsightsCard(allTasks: <TaskEntity>[]),
          ),
        ),
      );

      expect(find.text('0h 00m of 35h · 0%'), findsOneWidget);
      expect(
        find.text('No completed blocks recorded this week yet.'),
        findsOneWidget,
      );
    });
  });

  group('StreakHistorySheet', () {
    testWidgets('renders freeze-used and streak-break rows accurately',
        (tester) async {
      const summary = ProgressSummary(
        days: [
          DailyStatsRecord(
            day: '2026-12-10',
            focusMinutes: 60,
            solves: 1,
            tasksDone: 2,
            points: 5,
            rating: 802,
            isWorkDay: true,
            froze: false,
          ),
          DailyStatsRecord(
            day: '2026-12-11',
            focusMinutes: 55,
            solves: 0,
            tasksDone: 1,
            points: 2,
            rating: 804,
            isWorkDay: true,
            froze: false,
          ),
          DailyStatsRecord(
            day: '2026-12-12',
            focusMinutes: 0,
            solves: 0,
            tasksDone: 0,
            points: 0,
            rating: 804,
            isWorkDay: false,
            froze: true,
          ),
          DailyStatsRecord(
            day: '2026-12-13',
            focusMinutes: 0,
            solves: 0,
            tasksDone: 0,
            points: 0,
            rating: 799,
            isWorkDay: false,
            froze: false,
          ),
          DailyStatsRecord(
            day: '2026-12-14',
            focusMinutes: 50,
            solves: 0,
            tasksDone: 1,
            points: 2,
            rating: 801,
            isWorkDay: true,
            froze: false,
          ),
        ],
        currentStreak: 1,
        totalPoints: 9,
        currentRating: 801,
        tierName: 'Newbie',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () =>
                    StreakHistorySheet.show(context, summary: summary),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('STREAK HISTORY'), findsOneWidget);
      expect(find.text('Freeze used · streak saved'), findsOneWidget);
      expect(find.text('Streak broke'), findsOneWidget);
      expect(find.text('+5 pts'), findsOneWidget);
      expect(find.text('60m · 2 tasks done · 1 solve'), findsOneWidget);
      // Summary tiles: current=1, best=2, freezes=1
      expect(find.text('2'), findsOneWidget);
    });
  });
}
