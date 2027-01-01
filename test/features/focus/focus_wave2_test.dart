import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/core/errors/failures.dart';
import 'package:syncpulse/core/sync/synced_row_engine.dart';
import 'package:syncpulse/core/time/clock.dart';
import 'package:syncpulse/features/focus/data/repositories/focus_repository_impl.dart';
import 'package:syncpulse/features/focus/domain/entities/focus_session.dart';
import 'package:syncpulse/features/focus/domain/repositories/focus_repository.dart';
import 'package:syncpulse/features/focus/presentation/cubit/focus_cubit.dart';
import 'package:syncpulse/features/focus/presentation/cubit/focus_state.dart';
import 'package:syncpulse/features/focus/presentation/pages/focus_history_page.dart';
import 'package:syncpulse/features/focus/presentation/pages/focus_screen_page.dart';

class _MutableClock implements Clock {
  _MutableClock(this._now);

  DateTime _now;

  void advance(Duration delta) {
    _now = _now.add(delta);
  }

  @override
  DateTime now() => _now;
}

class _FakeFocusRepository implements FocusRepository {
  _FakeFocusRepository({this.sessions = const <FocusSession>[]});

  final List<FocusSession> sessions;

  @override
  Future<void> checkpointRunningSession(
    String id, {
    required int actualMinutes,
  }) async {}

  @override
  Future<void> updateSessionReflection(
    String id, {
    String? quality,
    String? note,
  }) async {}

  @override
  Future<({Failure? failure, FocusSession? value})> abandonSession(
    String id, {
    required int actualMinutes,
  }) async => (failure: null, value: null);

  @override
  Future<({Failure? failure, FocusSession? value})> finishSession(
    String id, {
    int? actualMinutes,
  }) async => (failure: null, value: null);

  @override
  Future<({Failure? failure, List<FocusSession>? value})> getAllSessions() async =>
      (failure: null, value: List<FocusSession>.from(sessions));

  @override
  Future<({Failure? failure, FocusSession? value})> pauseSession(
    String id,
  ) async {
    final now = DateTime.utc(2026, 12, 24, 10, 0);
    return (
      failure: null,
      value: FocusSession(
        id: id,
        startedAt: now,
        plannedMinutes: 50,
        status: FocusSession.statusRunning,
        pausedAt: now,
        updatedAt: now,
      ),
    );
  }

  @override
  Future<({Failure? failure, FocusSession? value})> resumeSession(
    String id,
  ) async {
    final now = DateTime.utc(2026, 12, 24, 10, 0);
    return (
      failure: null,
      value: FocusSession(
        id: id,
        startedAt: now,
        plannedMinutes: 50,
        status: FocusSession.statusRunning,
        updatedAt: now,
      ),
    );
  }

  @override
  Future<({Failure? failure, FocusSession? value})> getRunningSession() async =>
      (failure: null, value: null);

  @override
  Future<({Failure? failure, List<FocusSession>? value})> getSessionsForDay(
    DateTime localDay,
  ) async => (failure: null, value: const <FocusSession>[]);

  @override
  Future<({Failure? failure, List<FocusSession>? value})>
  reconcileExpiredSessions() async =>
      (failure: null, value: const <FocusSession>[]);

  @override
  Future<({Failure? failure, FocusSession? value})> startSession({
    String? taskId,
    int plannedMinutes = 50,
    String kind = FocusSession.kindFocus,
  }) async {
    final now = DateTime.utc(2026, 12, 24, 10, 0);
    return (
      failure: null,
      value: FocusSession(
        id: 'fake-${sessions.length + 1}',
        taskId: taskId,
        startedAt: now,
        plannedMinutes: plannedMinutes,
        status: FocusSession.statusRunning,
        kind: kind,
        updatedAt: now,
      ),
    );
  }
}

void main() {
  sqfliteFfiInit();

  late LocalDatabase localDb;
  late _MutableClock clock;
  late FocusRepositoryImpl repo;
  late FocusCubit cubit;

  setUp(() {
    localDb = LocalDatabase(
      databaseFactoryOverride: databaseFactoryFfi,
      databasePathOverride: inMemoryDatabasePath,
    );
    clock = _MutableClock(DateTime.utc(2026, 12, 24, 10, 0));
    repo = FocusRepositoryImpl(
      database: localDb,
      syncEngine: SyncedRowEngine(localDb),
      clock: clock,
    );
    cubit = FocusCubit(repository: repo, clock: clock);
  });

  tearDown(() async {
    await cubit.close();
    await localDb.close();
  });

  group('FocusCubit pause & resume', () {
    test('pauseBlock freezes remaining duration while clock advances and resumeBlock preserves paused time', () async {
      await cubit.startBlock(plannedMinutes: 50);

      // Advance 10 minutes into the block -> 40m remaining.
      clock.advance(const Duration(minutes: 10));
      await cubit.pauseBlock();

      final paused = cubit.state as FocusRunning;
      expect(paused.isPaused, isTrue);
      expect(paused.pausedRemaining, const Duration(minutes: 40));
      expect(paused.remainingDuration, const Duration(minutes: 40));
      expect(paused.todayFocusedMinutes, 10);

      // Advance wall clock by 15 minutes while paused.
      clock.advance(const Duration(minutes: 15));
      expect(cubit.todayFocusedMinutes, 10);
      expect((cubit.state as FocusRunning).remainingDuration, const Duration(minutes: 40));

      // Resume -> still 40m remaining because paused time was offset.
      await cubit.resumeBlock();
      final resumed = cubit.state as FocusRunning;
      expect(resumed.isPaused, isFalse);
      expect(resumed.pausedRemaining, isNull);
      expect(resumed.remainingDuration, const Duration(minutes: 40));
      expect(resumed.todayFocusedMinutes, 10);

      // Advance another 5 minutes -> finish records 15 active minutes (not 30).
      clock.advance(const Duration(minutes: 5));
      await cubit.finishBlock();
      expect(cubit.state, isA<FocusIdle>());
      expect(cubit.todayFocusedMinutes, 15);

      final all = (await repo.getAllSessions()).value!;
      expect(all, hasLength(1));
      expect(all.first.actualMinutes, 15);
    });
  });

  group('FocusCubit short break mode', () {
    test('startBreak runs countdown without writing a DB row or inflating todayFocusedMinutes', () async {
      cubit.startBreak(minutes: 5);

      final brk = cubit.state as FocusBreak;
      expect(brk.plannedMinutes, 5);
      expect(brk.remainingDuration, const Duration(minutes: 5));
      expect(brk.todayFocusedMinutes, 0);
      expect(cubit.todayFocusedMinutes, 0);

      final all = (await repo.getAllSessions()).value!;
      expect(all, isEmpty);

      cubit.endBreak();
      expect(cubit.state, isA<FocusIdle>());
      expect(cubit.todayFocusedMinutes, 0);
    });
  });

  group('FocusScreenPage controls', () {
    testWidgets('shows PAUSE/RESUME when running and Take a break pills when idle', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeClock = _MutableClock(DateTime.utc(2026, 12, 24, 10, 0));
      final fakeCubit = FocusCubit(
        repository: _FakeFocusRepository(),
        clock: fakeClock,
      );
      addTearDown(fakeCubit.close);

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<FocusCubit>.value(
            value: fakeCubit,
            child: const FocusScreenPage(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Take a break'), findsOneWidget);
      expect(find.text('5m'), findsOneWidget);
      expect(find.text('10m'), findsOneWidget);

      await tester.tap(find.text('START BLOCK'));
      await tester.pump();
      await tester.pump();

      expect(fakeCubit.state, isA<FocusRunning>());
      expect(find.text('PAUSE'), findsOneWidget);
      await tester.tap(find.text('PAUSE'));
      await tester.pump();
      await tester.pump();

      expect((fakeCubit.state as FocusRunning).isPaused, isTrue);
      expect(find.text('RESUME'), findsOneWidget);
      expect(find.text('PAUSED'), findsOneWidget);
    });
  });

  group('FocusHistoryPage', () {
    testWidgets('renders empty state when there are no sessions', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: FocusHistoryPage(
            repository: _FakeFocusRepository(),
            clock: _MutableClock(DateTime.utc(2026, 12, 24, 12, 0)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No focus sessions yet.'), findsOneWidget);
    });

    testWidgets('renders grouped sessions and weekly total', (tester) async {
      final todayStart = DateTime(2026, 12, 24, 9, 30).toUtc();
      final yesterdayStart = DateTime(2026, 12, 23, 14, 0).toUtc();
      final fakeRepo = _FakeFocusRepository(
        sessions: [
          FocusSession(
            id: 's1',
            taskId: 'task-alpha',
            startedAt: todayStart,
            endedAt: todayStart.add(const Duration(minutes: 50)),
            plannedMinutes: 50,
            actualMinutes: 50,
            status: FocusSession.statusCompleted,
            updatedAt: todayStart.add(const Duration(minutes: 50)),
          ),
          FocusSession(
            id: 's2',
            startedAt: yesterdayStart,
            endedAt: yesterdayStart.add(const Duration(minutes: 25)),
            plannedMinutes: 50,
            actualMinutes: 25,
            status: FocusSession.statusAbandoned,
            updatedAt: yesterdayStart.add(const Duration(minutes: 25)),
          ),
        ],
      );
      final displayClock = _MutableClock(DateTime(2026, 12, 24, 12, 0).toUtc());

      await tester.pumpWidget(
        MaterialApp(
          home: FocusHistoryPage(repository: fakeRepo, clock: displayClock),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1h 15m this week \u00B7 2 sessions'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('50m / 50m'), findsOneWidget);
      expect(find.text('25m / 50m'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Abandoned'), findsOneWidget);
      expect(find.text('task-alpha'), findsOneWidget);
    });
  });
}
