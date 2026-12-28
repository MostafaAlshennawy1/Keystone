import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/core/sync/synced_row_engine.dart';
import 'package:syncpulse/core/time/clock.dart';
import 'package:syncpulse/features/progress/data/daily_stats_calculator.dart';
import 'package:syncpulse/features/unlocks/data/unlocks_repository.dart';
import 'package:syncpulse/features/unlocks/domain/unlock_evaluator.dart';
import 'package:syncpulse/features/unlocks/presentation/pages/unlocks_page.dart';

void main() {
  sqfliteFfiInit();

  group('DailyStatsCalculator', () {
    late LocalDatabase localDb;
    late FixedClock clock;
    late DailyStatsCalculator calculator;

    setUp(() {
      localDb = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      clock = FixedClock(DateTime(2026, 12, 23, 18, 0));
      calculator = DailyStatsCalculator(database: localDb, clock: clock);
    });

    tearDown(() async {
      await localDb.close();
    });

    test('rebuildAll is idempotent and ignores deleted records', () async {
      final db = await localDb.database;

      final day1 = DateTime(2026, 12, 21, 10, 0).toIso8601String();
      final day3 = DateTime(2026, 12, 23, 9, 0).toIso8601String();

      await db.insert(LocalDatabase.tasksTable, {
        'id': 't-1',
        'title': 'Completed task',
        'priority': 2,
        'is_completed': 1,
        'is_synced': 0,
        'is_deleted': 0,
        'updated_at': day1,
        'completed_at': day1,
      });
      await db.insert(LocalDatabase.tasksTable, {
        'id': 't-del',
        'title': 'Deleted completed task',
        'priority': 1,
        'is_completed': 1,
        'is_synced': 0,
        'is_deleted': 1,
        'updated_at': day1,
        'completed_at': day1,
      });

      await db.insert(LocalDatabase.focusSessionsTable, {
        'id': 'fs-1',
        'started_at': day1,
        'actual_minutes': 50,
        'planned_minutes': 50,
        'status': 'completed',
        'kind': 'focus',
        'is_synced': 0,
        'is_deleted': 0,
        'updated_at': day1,
      });
      await db.insert(LocalDatabase.focusSessionsTable, {
        'id': 'fs-contest',
        'started_at': day3,
        'actual_minutes': 120,
        'planned_minutes': 120,
        'status': 'completed',
        'kind': 'contest',
        'is_synced': 0,
        'is_deleted': 0,
        'updated_at': day3,
      });
      await db.insert(LocalDatabase.focusSessionsTable, {
        'id': 'fs-del',
        'started_at': day3,
        'actual_minutes': 60,
        'planned_minutes': 60,
        'status': 'completed',
        'kind': 'focus',
        'is_synced': 0,
        'is_deleted': 1,
        'updated_at': day3,
      });

      await db.insert(LocalDatabase.proofEventsTable, {
        'id': 'pe-1',
        'kind': 'solve',
        'problem_key': '100A',
        'rating': 1000,
        'occurred_at': day1,
        'is_synced': 0,
        'is_deleted': 0,
        'updated_at': day1,
      });
      await db.insert(LocalDatabase.proofEventsTable, {
        'id': 'pe-del',
        'kind': 'solve',
        'problem_key': '100B',
        'rating': 1500,
        'occurred_at': day1,
        'is_synced': 0,
        'is_deleted': 1,
        'updated_at': day1,
      });

      final firstSummary = await calculator.rebuildAll();
      final firstRows = await db.query(
        LocalDatabase.dailyStatsTable,
        orderBy: 'day ASC',
      );

      final secondSummary = await calculator.rebuildAll();
      final secondRows = await db.query(
        LocalDatabase.dailyStatsTable,
        orderBy: 'day ASC',
      );

      expect(firstRows, hasLength(3));
      expect(secondRows, equals(firstRows));
      expect(secondSummary, equals(firstSummary));

      // Day 1: 1 task + 1 solve(1000 -> 2 pts) + 1 focus block = 4 pts
      expect(firstRows[0]['day'], '2026-12-21');
      expect(firstRows[0]['focus_minutes'], 50);
      expect(firstRows[0]['solves'], 1);
      expect(firstRows[0]['tasks_done'], 1);
      expect(firstRows[0]['points'], 4);
      expect(firstRows[0]['is_work_day'], 1);

      // Day 2: missed -> auto weekly freeze
      expect(firstRows[1]['day'], '2026-12-22');
      expect(firstRows[1]['froze'], 1);

      // Day 3: contest block (120m, 1 pt), deleted focus session ignored
      expect(firstRows[2]['day'], '2026-12-23');
      expect(firstRows[2]['focus_minutes'], 120);
      expect(firstRows[2]['points'], 1);
    });
  });

  group('UnlocksRepository', () {
    late LocalDatabase localDb;
    late FixedClock clock;
    late UnlocksRepository repository;

    setUp(() {
      localDb = LocalDatabase(
        databaseFactoryOverride: databaseFactoryFfi,
        databasePathOverride: inMemoryDatabasePath,
      );
      clock = FixedClock(DateTime.utc(2026, 12, 23, 12, 0));
      repository = UnlocksRepository(
        database: localDb,
        syncEngine: SyncedRowEngine(localDb),
        clock: clock,
      );
    });

    tearDown(() async {
      await localDb.close();
    });

    test('grants unlocks, lists records, and filters activeIds by expiry', () async {
      final now = clock.now();
      final activeRental = UnlockRecord(
        id: 'theme.rental.norse',
        kind: UnlockItem.kindShop,
        costPoints: 20,
        unlockedAt: now.subtract(const Duration(days: 1)),
        expiresAt: now.add(const Duration(days: 6)),
      );
      final expiredRental = UnlockRecord(
        id: 'widget.accent',
        kind: UnlockItem.kindShop,
        costPoints: 10,
        unlockedAt: now.subtract(const Duration(days: 10)),
        expiresAt: now.subtract(const Duration(days: 3)),
      );

      expect(await repository.grantUnlock(activeRental), isTrue);
      expect(await repository.grantUnlock(expiredRental), isTrue);

      final records = await repository.getRecords();
      expect(records, hasLength(2));
      expect(records.first.id, 'theme.rental.norse');

      final active = await repository.activeIds(now);
      expect(active, {'theme.rental.norse'});
    });
  });

  group('UnlocksPage', () {
    testWidgets('renders points, tier pill, tier unlocks, and Rent/Own actions', (
      tester,
    ) async {
      UnlockItem? rentedItem;
      UnlockItem? ownedItem;

      await tester.pumpWidget(
        MaterialApp(
          home: UnlocksPage(
            availablePoints: 120,
            lifetimePoints: 250,
            currentRating: 1050,
            tierName: 'Pupil',
            activeUnlockIds: const {'theme.rental.norse'},
            onRent: (item) => rentedItem = item,
            onOwn: (item) => ownedItem = item,
          ),
        ),
      );

      expect(find.text('AVAILABLE POINTS'), findsOneWidget);
      expect(find.text('120'), findsOneWidget);
      expect(find.text('· 250 lifetime'), findsOneWidget);
      expect(find.text('Pupil · 1,050'), findsOneWidget);
      expect(find.text('TIER UNLOCKS'), findsOneWidget);
      expect(find.text('Dim Focus Mode'), findsOneWidget);
      expect(find.text('Unlocked'), findsWidgets);
      expect(find.text('Requires 1,100'), findsWidgets);

      await tester.scrollUntilVisible(
        find.text('7-DAY SHOP RENTALS'),
        200,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('7-DAY SHOP RENTALS'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Norse Theme (7d Rental)'),
        200,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('Norse Theme (7d Rental)'), findsOneWidget);
      expect(find.text('20 pts / 7d · 70 pts own'), findsWidgets);
      expect(find.text('Owned'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.widgetWithText(FilledButton, 'Rent').first,
        200,
        scrollable: find.byType(Scrollable),
      );
      expect(find.widgetWithText(FilledButton, 'Rent'), findsWidgets);
      expect(find.widgetWithText(FilledButton, 'Own'), findsWidgets);

      final firstRentButton = find.widgetWithText(FilledButton, 'Rent').first;
      await tester.ensureVisible(firstRentButton);
      await tester.pumpAndSettle();
      await tester.tap(firstRentButton);
      await tester.pumpAndSettle();

      // Item 31: confirm spend dialog appears and requires confirmation.
      expect(rentedItem, isNull);
      await tester.tap(find.widgetWithText(FilledButton, 'Rent (20)'));
      await tester.pumpAndSettle();

      expect(rentedItem, isNotNull);
      expect(rentedItem!.id, 'theme.rental.eighties');

      final firstOwnButton = find.widgetWithText(FilledButton, 'Own').first;
      await tester.ensureVisible(firstOwnButton);
      await tester.pumpAndSettle();
      await tester.tap(firstOwnButton);
      await tester.pumpAndSettle();

      expect(ownedItem, isNull);
      await tester.tap(find.widgetWithText(FilledButton, 'Own (70)'));
      await tester.pumpAndSettle();

      expect(ownedItem, isNotNull);
      expect(ownedItem!.id, 'theme.rental.eighties');
    });
  });
}
