import 'dart:convert';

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

      expect(find.text('MostafaAlshennawy'), findsNothing);
      expect(find.byKey(const Key('cf_web_disabled_banner')), findsOneWidget);
      expect(find.text('1950D'), findsOneWidget);
      expect(find.text('2 attempts'), findsOneWidget);
      expect(find.text('graphs'), findsOneWidget);
      expect(find.text('1/5 (20%)'), findsOneWidget);
      expect(find.text('Codeforces Round 999 (Div. 2)'), findsOneWidget);
    });

    testWidgets(
      'sync persists cf_problems, cf_submissions, and deduplicated proof_events',
      (tester) async {
        final localDb = LocalDatabase(
          databaseFactoryOverride: databaseFactoryFfi,
          databasePathOverride: inMemoryDatabasePath,
        );
        addTearDown(localDb.close);

        final fakeApi = _FakeCodeforcesApi(
          submissions: [
            CfSubmissionDto(
              id: 101,
              problemKey: '2000A',
              problemName: 'Alpha',
              verdict: 'OK',
              submittedAt: DateTime.utc(2026, 12, 20, 12, 0),
              rating: 800,
              tags: const ['greedy'],
            ),
            CfSubmissionDto(
              id: 102,
              problemKey: '2000B',
              problemName: 'Beta',
              verdict: 'WRONG_ANSWER',
              submittedAt: DateTime.utc(2026, 12, 21, 12, 0),
              rating: 1200,
              tags: const ['dp'],
            ),
          ],
        );

        final db = (await tester.runAsync(() => localDb.database))!;
        await tester.pumpWidget(
          MaterialApp(
            home: CodeforcesPage(
              defaultHandle: 'tourist',
              api: fakeApi,
              localDatabase: localDb,
            ),
          ),
        );
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();

        await tester.tap(find.byKey(const Key('cf_sync_button')));
        await tester.pump();
        for (var i = 0; i < 30; i++) {
          final count = (await tester.runAsync(
            () => db.query(LocalDatabase.cfProblemsTable),
          ))!.length;
          if (count == 2) break;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        await tester.pump();

        final problems = await tester.runAsync(
          () => db.query(
            LocalDatabase.cfProblemsTable,
            orderBy: 'problem_key ASC',
          ),
        );
        expect(problems!, hasLength(2));
        expect(problems[0]['problem_key'], '2000A');
        expect(problems[0]['name'], 'Alpha');
        expect(problems[0]['rating'], 800);
        expect(jsonDecode(problems[0]['tags'] as String), ['greedy']);

        final submissions = await tester.runAsync(
          () => db.query(
            LocalDatabase.cfSubmissionsTable,
            orderBy: 'id ASC',
          ),
        );
        expect(submissions!, hasLength(2));
        expect(submissions[0]['id'], 101);
        expect(submissions[0]['verdict'], 'OK');
        expect(submissions[1]['id'], 102);
        expect(submissions[1]['verdict'], 'WRONG_ANSWER');

        final proofs = await tester.runAsync(
          () => db.query(LocalDatabase.proofEventsTable),
        );
        expect(proofs!, hasLength(1));
        expect(proofs.first['id'], 'cf-solve-101');
        expect(proofs.first['kind'], 'solve');
        expect(proofs.first['problem_key'], '2000A');
        expect(proofs.first['rating'], 800);
        expect(jsonDecode(proofs.first['tags'] as String), ['greedy']);
        expect(proofs.first['occurred_at'], '2026-12-20T12:00:00.000Z');
        expect(proofs.first['is_synced'], 0);
        expect(proofs.first['is_deleted'], 0);

        // Simulate prior sync and verify repeated sync ignores existing solve.
        await tester.runAsync(
          () => db.update(
            LocalDatabase.proofEventsTable,
            {'is_synced': 1},
            where: 'id = ?',
            whereArgs: ['cf-solve-101'],
          ),
        );

        await tester.tap(find.byKey(const Key('cf_sync_button')));
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pump();

        final proofsAfterResync = await tester.runAsync(
          () => db.query(LocalDatabase.proofEventsTable),
        );
        expect(proofsAfterResync!, hasLength(1));
        expect(proofsAfterResync.first['is_synced'], 1);
      },
    );

    testWidgets('loads cached cf_problems and cf_submissions offline on init', (
      tester,
    ) async {
      final localDb = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      addTearDown(localDb.close);

      await tester.runAsync(() async {
        await localDb.setSetting(
          CodeforcesPage.handleSettingKey,
          'offline_user',
        );
        final db = await localDb.database;
        await db.insert(LocalDatabase.cfProblemsTable, {
          'problem_key': '2010C',
          'name': 'Cached Problem',
          'rating': 1400,
          'tags': jsonEncode(['graphs']),
          'updated_at': '2026-12-22T10:00:00.000Z',
        });
        await db.insert(LocalDatabase.cfSubmissionsTable, {
          'id': 201,
          'problem_key': '2010C',
          'verdict': 'WRONG_ANSWER',
          'submitted_at': '2026-12-22T09:00:00.000Z',
          'rating': null,
          'tags': '[]',
          'updated_at': '2026-12-22T10:00:00.000Z',
        });
      });

      await tester.pumpWidget(
        MaterialApp(
          home: CodeforcesPage(
            localDatabase: localDb,
          ),
        ),
      );
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        if (find.text('2010C').evaluate().isNotEmpty) break;
      }

      expect(find.text('2010C'), findsOneWidget);
      expect(find.text('1400'), findsOneWidget);
      expect(find.text('graphs'), findsOneWidget);
      expect(find.text('Not enough tag data yet.'), findsOneWidget);
      expect(
        find.text('Not loaded yet. Enter a handle and tap Sync.'),
        findsNothing,
      );
    });
  });
}

class _FakeCodeforcesApi extends CodeforcesApi {
  _FakeCodeforcesApi({required this.submissions});

  final List<CfSubmissionDto> submissions;

  @override
  Future<({String? error, List<CfSubmissionDto> data})> fetchUserStatus({
    required String handle,
    int from = 1,
    int count = 200,
  }) async {
    return (error: null, data: submissions);
  }

  @override
  Future<({String? error, List<CfContestDto> data})> fetchContestList({
    bool gym = false,
  }) async {
    return (error: null, data: const <CfContestDto>[]);
  }
}
