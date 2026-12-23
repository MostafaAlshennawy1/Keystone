import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/core/time/clock.dart';
import 'package:syncpulse/features/onboarding/presentation/pages/onboarding_page.dart';
import 'package:syncpulse/features/plan/data/daily_plan_repository.dart';
import 'package:syncpulse/features/plan/domain/plan_generator.dart';
import 'package:syncpulse/modules/codeforces/codeforces_api.dart';
import 'package:syncpulse/modules/codeforces/domain/codeforces_analytics.dart';
import 'package:syncpulse/modules/codeforces/presentation/pages/codeforces_page.dart';

void main() {
  sqfliteFfiInit();

  group('OnboardingPage', () {
    testWidgets('navigates across all 3 cards and fires Get Started', (
      tester,
    ) async {
      var skipped = false;
      var started = false;

      await tester.pumpWidget(
        MaterialApp(
          home: OnboardingPage(
            onSkip: () => skipped = true,
            onGetStarted: () => started = true,
          ),
        ),
      );

      expect(find.text('Focus Blocks'), findsOneWidget);
      await tester.tap(find.byKey(const Key('onboarding_next_button')));
      await tester.pumpAndSettle();

      expect(find.text('3-Slot Daily Plan'), findsOneWidget);
      await tester.tap(find.byKey(const Key('onboarding_next_button')));
      await tester.pumpAndSettle();

      expect(find.text('Streak & Weekly Review'), findsOneWidget);
      await tester.tap(find.byKey(const Key('onboarding_get_started_button')));
      await tester.pumpAndSettle();

      expect(started, isTrue);
      expect(skipped, isFalse);
    });

    testWidgets('fires Skip callback from first card', (tester) async {
      var skipped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: OnboardingPage(
            onSkip: () => skipped = true,
            onGetStarted: () {},
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('onboarding_skip_button')));
      await tester.pumpAndSettle();

      expect(skipped, isTrue);
    });
  });

  group('DailyPlanRepository', () {
    late LocalDatabase localDb;
    late FixedClock clock;
    late DailyPlanRepository repository;

    setUp(() {
      localDb = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      clock = FixedClock(DateTime.utc(2026, 12, 23, 8, 0));
      repository = DailyPlanRepository(
        localDatabase: localDb,
        clock: clock,
      );
    });

    tearDown(() async {
      await localDb.close();
    });

    test('persists, reloads, and soft-deletes removed slots', () async {
      const day = '2026-12-23';
      await repository.savePlan(day, const [
        PlanSlotItem(
          slotIndex: 0,
          taskId: 't-1',
          title: 'Study DP',
          source: PlanSlotItem.sourceManual,
        ),
        PlanSlotItem(
          slotIndex: 1,
          taskId: 't-2',
          title: 'Solve 1800C',
          problemKey: '1800C',
          source: PlanSlotItem.sourceAuto,
        ),
      ]);

      final loaded = await repository.getPlanForDay(day);
      expect(loaded, hasLength(2));
      expect(loaded[0].title, 'Study DP');
      expect(loaded[0].isLocked, isTrue);
      expect(loaded[1].problemKey, '1800C');

      clock.advance(const Duration(minutes: 5));
      await repository.savePlan(day, const [
        PlanSlotItem(
          slotIndex: 0,
          taskId: 't-1',
          title: 'Study DP (updated)',
          source: PlanSlotItem.sourceManual,
          isDone: true,
        ),
      ]);

      final reloaded = await repository.getPlanForDay(day);
      expect(reloaded, hasLength(1));
      expect(reloaded.first.title, 'Study DP (updated)');
      expect(reloaded.first.isDone, isTrue);
    });

    test('generateAndPersist carries unfinished yesterday items', () async {
      await repository.savePlan('2026-12-22', const [
        PlanSlotItem(
          slotIndex: 0,
          taskId: 'y-1',
          title: 'Finish graph notes',
          source: PlanSlotItem.sourceAuto,
          isDone: false,
        ),
        PlanSlotItem(
          slotIndex: 1,
          taskId: 'y-2',
          title: 'Done task',
          source: PlanSlotItem.sourceAuto,
          isDone: true,
        ),
      ]);

      final generated = await repository.generateAndPersist(
        '2026-12-23',
        const [
          (
            id: 'b-1',
            title: 'Revise BFS',
            category: 'study',
            problemKey: null,
            priority: 2,
          ),
          (
            id: 'b-2',
            title: 'Upsolve 1900B',
            category: 'practice',
            problemKey: '1900B',
            priority: 1,
          ),
        ],
      );

      expect(generated, hasLength(3));
      expect(generated[0].taskId, 'y-1');
      expect(generated[0].carriedFrom, '2026-12-22');
      expect(generated[1].taskId, 'b-1');
      expect(generated[2].problemKey, '1900B');

      final persisted = await repository.getPlanForDay('2026-12-23');
      expect(persisted, equals(generated));
    });
  });

  group('CodeforcesPage', () {
    testWidgets('renders default handle, preloaded queues, and web banner', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: CodeforcesPage(
            isWebOverride: true,
            initialUpsolveQueue: [
              UpsolveItem(
                problemKey: '1950D',
                attempts: 2,
                lastSubmittedAt: DateTime.utc(2026, 12, 22, 18, 0),
                rating: 1200,
                tags: const ['dp', 'greedy'],
              ),
            ],
            initialWeakTags: const [
              TagMasteryItem(
                tag: 'graphs',
                attempted: 5,
                solved: 1,
                solveRate: 0.2,
              ),
            ],
            initialContests: [
              CfContestDto(
                id: 2050,
                name: 'Codeforces Round 999 (Div. 2)',
                phase: 'BEFORE',
                durationSeconds: 7200,
                startTime: DateTime.utc(2026, 12, 28, 14, 35),
              ),
            ],
          ),
        ),
      );

      expect(find.text('MostafaAlshennawy'), findsOneWidget);
      expect(find.byKey(const Key('cf_web_disabled_banner')), findsOneWidget);
      expect(find.text('1950D'), findsOneWidget);
      expect(find.text('2 attempts'), findsOneWidget);
      expect(find.text('graphs'), findsOneWidget);
      expect(find.text('1/5 (20%)'), findsOneWidget);
      expect(find.text('Codeforces Round 999 (Div. 2)'), findsOneWidget);
    });
  });
}
