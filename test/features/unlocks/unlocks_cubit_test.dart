import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/core/sync/synced_row_engine.dart';
import 'package:syncpulse/core/time/clock.dart';
import 'package:syncpulse/features/progress/data/daily_stats_calculator.dart';
import 'package:syncpulse/features/unlocks/data/unlocks_repository.dart';
import 'package:syncpulse/features/unlocks/domain/unlock_evaluator.dart';
import 'package:syncpulse/features/unlocks/presentation/cubit/unlocks_cubit.dart';
import 'package:syncpulse/features/unlocks/presentation/cubit/unlocks_state.dart';
import 'package:syncpulse/features/unlocks/presentation/pages/unlocks_page.dart';

void main() {
  sqfliteFfiInit();

  Future<void> seedLifetimePoints({
    required LocalDatabase localDb,
    required DateTime baseDay,
    required int days,
    required int solvesPerDay,
    int solveRating = 1400,
  }) async {
    final db = await localDb.database;
    var index = 0;
    for (var d = 0; d < days; d++) {
      final day = baseDay.add(Duration(days: d));
      for (var s = 0; s < solvesPerDay; s++) {
        index++;
        final ts = day.add(Duration(minutes: s + 1)).toIso8601String();
        await db.insert(LocalDatabase.proofEventsTable, {
          'id': 'pe-$index',
          'kind': 'solve',
          'problem_key': 'P$index',
          'rating': solveRating,
          'occurred_at': ts,
          'is_synced': 0,
          'is_deleted': 0,
          'updated_at': ts,
        });
      }
    }
  }

  group('UnlocksCubit', () {
    late LocalDatabase localDb;
    late FixedClock clock;
    late UnlocksRepository repository;
    late DailyStatsCalculator statsCalculator;
    late UnlocksCubit cubit;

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
      statsCalculator = DailyStatsCalculator(database: localDb, clock: clock);
      cubit = UnlocksCubit(
        unlocksRepository: repository,
        statsCalculator: statsCalculator,
        clock: clock,
      );
    });

    tearDown(() async {
      await cubit.close();
      await localDb.close();
    });

    test('computes lifetime, spent, and available points and excludes expired rentals from activeUnlockIds', () async {
      // 2 days * 5 solves/day * 4 pts (rating 1400) = 40 lifetime points
      await seedLifetimePoints(
        localDb: localDb,
        baseDay: DateTime.utc(2026, 12, 22, 9, 0),
        days: 2,
        solvesPerDay: 5,
      );

      final now = clock.now();
      await repository.grantUnlock(
        UnlockRecord(
          id: 'widget.accent',
          kind: UnlockItem.kindShop,
          costPoints: 10,
          unlockedAt: now.subtract(const Duration(days: 10)),
          expiresAt: now.subtract(const Duration(days: 3)),
        ),
      );
      await repository.grantUnlock(
        UnlockRecord(
          id: 'focus.grain',
          kind: UnlockItem.kindShop,
          costPoints: 10,
          unlockedAt: now.subtract(const Duration(days: 1)),
          expiresAt: now.add(const Duration(days: 6)),
        ),
      );

      await cubit.load();

      expect(cubit.state, isA<UnlocksLoaded>());
      final loaded = cubit.state as UnlocksLoaded;

      expect(loaded.lifetimePoints, 40);
      expect(loaded.spentPoints, 20);
      expect(loaded.availablePoints, 20);
      expect(loaded.activeUnlockIds, contains('focus.grain'));
      expect(loaded.activeUnlockIds, isNot(contains('widget.accent')));
      expect(loaded.rentalExpiries.keys, contains('focus.grain'));
      expect(loaded.rentalExpiries.keys, isNot(contains('widget.accent')));
      expect(loaded.permanentlyOwnedIds, isEmpty);
    });

    test('active rental of theme.rental.norse normalizes to include theme.norse', () async {
      await seedLifetimePoints(
        localDb: localDb,
        baseDay: DateTime.utc(2026, 12, 22, 9, 0),
        days: 2,
        solvesPerDay: 5,
      );

      final norseRental = UnlockEvaluator.byId('theme.rental.norse')!;
      final ok = await cubit.rentItem(norseRental);

      expect(ok, isTrue);
      final loaded = cubit.state as UnlocksLoaded;
      expect(loaded.activeUnlockIds, contains('theme.rental.norse'));
      expect(loaded.activeUnlockIds, contains('theme.norse'));
      expect(loaded.rentalExpiries, contains('theme.rental.norse'));
      expect(loaded.permanentlyOwnedIds, isNot(contains('theme.rental.norse')));

      // Also verify static helper directly for both themes.
      expect(
        UnlocksCubit.normalizeFocusUnlockIds({'theme.rental.eighties'}),
        equals({'theme.rental.eighties', 'theme.eighties'}),
      );
    });

    test('Rent -> Own upgrade sets expiresAt to null and marks permanentlyOwnedIds', () async {
      // 5 days * 5 solves/day * 4 pts = 100 lifetime points (rent=20, own=70)
      await seedLifetimePoints(
        localDb: localDb,
        baseDay: DateTime.utc(2026, 12, 19, 9, 0),
        days: 5,
        solvesPerDay: 5,
      );

      final norseRental = UnlockEvaluator.byId('theme.rental.norse')!;
      expect(await cubit.rentItem(norseRental), isTrue);

      // Advance clock so LWW upsert accepts the ownership upgrade row.
      clock.advance(const Duration(minutes: 5));

      expect(await cubit.ownItem(norseRental), isTrue);

      final records = await repository.getRecords();
      final itemRecords = records
          .where((r) => r.id.split('@').first == norseRental.id)
          .toList();
      // Item 16: rental and own purchases are separate immutable ledger entries
      // so upgrading never refunds the earlier rental charge.
      expect(itemRecords, hasLength(2));
      final ownRecord = itemRecords.firstWhere((r) => r.expiresAt == null);
      expect(ownRecord.costPoints, UnlocksPage.defaultOwnCost(norseRental));
      expect(
        itemRecords.fold<int>(0, (sum, r) => sum + r.costPoints),
        norseRental.costPoints + UnlocksPage.defaultOwnCost(norseRental),
      );

      final loaded = cubit.state as UnlocksLoaded;
      expect(loaded.permanentlyOwnedIds, contains(norseRental.id));
      expect(loaded.rentalExpiries, isNot(contains(norseRental.id)));
      expect(loaded.activeUnlockIds, contains('theme.norse'));
    });

    test('unaffordable purchase is rejected without writing a record', () async {
      // 1 day * 1 solve * 4 pts = 4 lifetime points (less than 10 pt rental)
      await seedLifetimePoints(
        localDb: localDb,
        baseDay: DateTime.utc(2026, 12, 23, 9, 0),
        days: 1,
        solvesPerDay: 1,
      );

      final grain = UnlockEvaluator.byId('focus.grain')!;
      expect(await cubit.rentItem(grain), isFalse);

      final records = await repository.getRecords();
      expect(records, isEmpty);

      final loaded = cubit.state as UnlocksLoaded;
      expect(loaded.availablePoints, 4);
      expect(loaded.feedbackMessage, isNotNull);
    });

    testWidgets('UnlocksPage.connected renders live cubit state and rental expiry badge', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await seedLifetimePoints(
          localDb: localDb,
          baseDay: DateTime.utc(2026, 12, 22, 9, 0),
          days: 2,
          solvesPerDay: 5,
        );
        final now = clock.now();
        await repository.grantUnlock(
          UnlockRecord(
            id: 'theme.rental.norse',
            kind: UnlockItem.kindShop,
            costPoints: 20,
            unlockedAt: now,
            expiresAt: DateTime.now().toUtc().add(const Duration(days: 5)),
          ),
        );
        await cubit.load();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<UnlocksCubit>.value(
            value: cubit,
            child: UnlocksPage.connected(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('20'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Norse Theme (7d Rental)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('Rented ·'), findsOneWidget);
    });
  });
}
