import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/features/plan/domain/plan_generator.dart';
import 'package:syncpulse/features/progress/domain/progress_rules.dart';
import 'package:syncpulse/features/unlocks/domain/unlock_evaluator.dart';

void main() {
  test('ProgressRules caps task pts at 5/day, grants freeze, and applies rating', () {
    final summary = ProgressRules.compute(
      today: '2026-12-23',
      activities: const [
        DailyActivityInput(
          day: '2026-12-21',
          focusMinutes: 300,
          completedFocusBlocks: 6,
          tasksDone: 8, // capped at 5
          solveRatings: [1000], // +2 pts, +3 hard solve (1000 >= 800+200)
        ),
        // 2026-12-22 missed -> auto weekly freeze
        DailyActivityInput(
          day: '2026-12-23',
          focusMinutes: 50,
          completedFocusBlocks: 1,
        ),
      ],
    );

    expect(summary.days, hasLength(3));
    // Day 1: 5 (tasks cap) + 2 (solve 1000) + 6 (blocks) + 3 (300m bonus) = 16
    expect(summary.days[0].points, 16);
    expect(summary.days[0].rating, 805); // 800 + 2 work day + 3 hard solve
    expect(summary.days[1].froze, isTrue);
    expect(summary.days[1].rating, 805); // unchanged on freeze
    expect(summary.days[2].rating, 807); // +2 work day
    expect(summary.currentStreak, 2); // frozen day preserves streak
    expect(summary.totalPoints, 17);
  });

  test('PlanGenerator preserves locked assistant/manual slots and caps at 3', () {
    final plan = PlanGenerator.generate(
      today: '2026-12-23',
      existingToday: const [
        PlanSlotItem(
          slotIndex: 0,
          title: 'Locked assistant slot',
          source: PlanSlotItem.sourceAssistant,
        ),
      ],
      yesterdayUnfinished: const [
        PlanSlotItem(slotIndex: 0, taskId: 'y1', title: 'Carry 1'),
        PlanSlotItem(slotIndex: 1, taskId: 'y2', title: 'Carry 2'),
      ],
      backlog: const [
        (id: 'b1', title: 'Study task', category: 'study', problemKey: null, priority: 2),
      ],
    );

    expect(plan, hasLength(3));
    expect(plan[0].title, 'Locked assistant slot');
    expect(plan[1].taskId, 'y1');
    expect(plan[1].carriedFrom, '2026-12-22');
    expect(plan[2].taskId, 'y2');
  });

  test('UnlockEvaluator handles expiry and available points balance', () {
    final now = DateTime.utc(2026, 12, 23);
    final records = [
      UnlockRecord(
        id: 'theme.rental.norse',
        kind: UnlockItem.kindShop,
        costPoints: 20,
        unlockedAt: now.subtract(const Duration(days: 2)),
        expiresAt: now.add(const Duration(days: 5)),
      ),
      UnlockRecord(
        id: 'widget.accent',
        kind: UnlockItem.kindShop,
        costPoints: 10,
        unlockedAt: now.subtract(const Duration(days: 10)),
        expiresAt: now.subtract(const Duration(days: 3)),
      ),
    ];

    expect(UnlockEvaluator.activeUnlocks(records, now), {'theme.rental.norse'});
    expect(UnlockEvaluator.pointsAvailable(50, records), 20);
  });
}
