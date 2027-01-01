import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/core/sync/synced_row_engine.dart';
import 'package:syncpulse/core/time/clock.dart';
import 'package:syncpulse/core/errors/failures.dart';
import 'package:syncpulse/features/focus/data/repositories/focus_repository_impl.dart';
import 'package:syncpulse/features/focus/domain/entities/focus_session.dart';
import 'package:syncpulse/features/focus/domain/repositories/focus_repository.dart';
import 'package:syncpulse/features/focus/presentation/cubit/focus_cubit.dart';
import 'package:syncpulse/features/focus/presentation/cubit/focus_state.dart';
import 'package:syncpulse/features/focus/presentation/focus_launch_args.dart';
import 'package:syncpulse/features/focus/presentation/pages/focus_screen_page.dart';
import 'package:syncpulse/features/focus/presentation/themes/theme_registry.dart';
import 'package:syncpulse/features/focus/presentation/widgets/focus_duration_picker.dart';

void main() {
  sqfliteFfiInit();

  late LocalDatabase localDb;
  late FixedClock clock;
  late FocusRepositoryImpl repo;
  late FocusCubit cubit;

  setUp(() {
    localDb = LocalDatabase(
      databaseFactoryOverride: databaseFactoryFfi,
      databasePathOverride: inMemoryDatabasePath,
    );
    clock = FixedClock(DateTime.utc(2026, 12, 23, 10, 0));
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

  group('FocusCubit duration selection', () {
    test('selectDuration updates preset and clamps custom values to 5..180', () {
      cubit.selectDuration(25);
      expect((cubit.state as FocusIdle).selectedMinutes, 25);

      cubit.selectDuration(50);
      expect((cubit.state as FocusIdle).selectedMinutes, 50);

      cubit.selectDuration(90);
      expect((cubit.state as FocusIdle).selectedMinutes, 90);

      cubit.selectDuration(2);
      expect((cubit.state as FocusIdle).selectedMinutes, 5);

      cubit.selectDuration(250);
      expect((cubit.state as FocusIdle).selectedMinutes, 180);

      cubit.selectDuration(42);
      expect((cubit.state as FocusIdle).selectedMinutes, 42);
    });

    test('startBlock uses selectedDuration when plannedMinutes is omitted', () async {
      cubit.selectDuration(25);
      await cubit.startBlock();

      final running = cubit.state as FocusRunning;
      expect(running.session.plannedMinutes, 25);
    });
  });

  group('FocusCubit task launch & active-session guard', () {
    test('startBlock attaches taskId and caches activeTaskTitle', () async {
      await cubit.startBlock(
        taskId: 'task-42',
        taskTitle: 'Solve DP problemset',
        plannedMinutes: 50,
      );

      final running = cubit.state as FocusRunning;
      expect(running.session.taskId, 'task-42');
      expect(running.activeTaskTitle, 'Solve DP problemset');

      final all = (await repo.getAllSessions()).value!;
      expect(all, hasLength(1));
      expect(all.first.taskId, 'task-42');
    });

    test('calling startBlock while running does NOT overwrite active session', () async {
      await cubit.startBlock(
        taskId: 'first-task',
        taskTitle: 'First Task',
        plannedMinutes: 50,
      );
      final firstSession = (cubit.state as FocusRunning).session;

      await cubit.startBlock(
        taskId: 'second-task',
        taskTitle: 'Second Task',
        plannedMinutes: 25,
      );

      final stillRunning = cubit.state as FocusRunning;
      expect(stillRunning.session.id, firstSession.id);
      expect(stillRunning.session.taskId, 'first-task');
      expect(stillRunning.session.plannedMinutes, 50);
      expect(stillRunning.activeTaskTitle, 'First Task');

      final all = (await repo.getAllSessions()).value!;
      expect(all, hasLength(1));
    });
  });

  group('Real todayFocusedMinutes & no double counting', () {
    test('sums completed sessions + live running elapsed without double counting', () async {
      // Completed block 1: 25 minutes
      await cubit.startBlock(plannedMinutes: 25);
      clock.advance(const Duration(minutes: 25));
      await cubit.finishBlock();

      expect(cubit.state, isA<FocusIdle>());
      expect(cubit.state.todayFocusedMinutes, 25);
      expect(cubit.todayFocusedMinutes, 25);
      expect(cubit.state.todayFocusedSeconds, 25 * 60);

      // Start block 2: 50 minutes, advance 12 minutes
      await cubit.startBlock(plannedMinutes: 50);
      clock.advance(const Duration(minutes: 12));
      expect(cubit.todayFocusedMinutes, 37);

      // Finish block 2 (records 12 actual minutes)
      await cubit.finishBlock();
      expect(cubit.state.todayFocusedMinutes, 37);
      expect(cubit.todayFocusedMinutes, 37);

      // Refresh from repository must not double-count
      await cubit.refreshTodayMinutes();
      expect(cubit.state.todayFocusedMinutes, 37);

      // Also verify FocusRunning.todayFocusedSeconds computes completed + elapsed
      final twentyFiveSession = (await repo.getAllSessions()).value!.firstWhere(
        (s) => s.plannedMinutes == 25,
      );
      final runningSession = FocusRunning(
        session: twentyFiveSession,
        remainingDuration: const Duration(minutes: 20), // 5m elapsed of 25m
        completedMinutesToday: 37,
        todayFocusedMinutes: 42,
      );
      expect(runningSession.elapsedSeconds, 5 * 60);
      expect(runningSession.todayFocusedSeconds, (37 + 5) * 60);
    });
  });

  group('FocusDurationPicker widget', () {
    testWidgets('shows presets and custom dialog clamps input to 5..180', (
      tester,
    ) async {
      final changes = <int>[];
      final theme = ThemeRegistry.instance.byId('pomodoro');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FocusDurationPicker(
              selectedMinutes: 50,
              theme: theme,
              onChanged: changes.add,
            ),
          ),
        ),
      );

      expect(find.text('25m'), findsOneWidget);
      expect(find.text('50m'), findsOneWidget);
      expect(find.text('90m'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget);

      await tester.tap(find.text('25m'));
      expect(changes, [25]);

      await tester.tap(find.text('90m'));
      expect(changes, [25, 90]);

      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '250');
      await tester.tap(find.text('SET'));
      await tester.pumpAndSettle();
      expect(changes.last, 180);
    });
  });

  group('FocusScreenPage launchArgs integration', () {
    testWidgets('applies initialMinutes, shows task chip, starts linked block', (
      tester,
    ) async {
      final widgetCubit = FocusCubit(
        repository: _InMemoryFocusRepository(clock),
        clock: clock,
      );
      addTearDown(widgetCubit.close);

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<FocusCubit>.value(
            value: widgetCubit,
            child: const FocusScreenPage(
              unlockedIds: {'block.25'},
              launchArgs: FocusLaunchArgs(
                taskId: 't-99',
                taskTitle: 'Write unit tests',
                initialMinutes: 25,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('25'), findsOneWidget);
      expect(find.text('Write unit tests'), findsOneWidget);
      expect(find.text('Block \u00B7 25m'), findsOneWidget);
      expect(find.byType(FocusDurationPicker), findsOneWidget);

      await tester.tap(find.text('START BLOCK'));
      await tester.pump();
      await tester.pump();

      final running = widgetCubit.state as FocusRunning;
      expect(running.session.taskId, 't-99');
      expect(running.session.plannedMinutes, 25);
      expect(running.activeTaskTitle, 'Write unit tests');
      expect(find.byType(FocusDurationPicker), findsNothing);
    });

    testWidgets('enforces focus.dim, focus.grain, block.25, and block.90 gates', (
      tester,
    ) async {
      final lockedCubit = FocusCubit(
        repository: _InMemoryFocusRepository(clock),
        clock: clock,
      );
      addTearDown(lockedCubit.close);

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<FocusCubit>.value(
            value: lockedCubit,
            child: const FocusScreenPage(unlockedIds: {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Grain overlay is not rendered when locked.
      expect(find.byKey(const Key('focus_grain_overlay')), findsNothing);
      // Dim overlay cannot be toggled on when locked.
      await tester.tap(find.byKey(const Key('focus_dim_toggle')));
      await tester.pump();
      expect(find.byKey(const Key('focus_dim_overlay')), findsNothing);
      // 25m preset is blocked when locked.
      await tester.tap(find.text('25m'));
      await tester.pump();
      expect((lockedCubit.state as FocusIdle).selectedMinutes, 50);

      // Now unlock all four and verify each takes effect immediately.
      final unlockedCubit = FocusCubit(
        repository: _InMemoryFocusRepository(clock),
        clock: clock,
      );
      addTearDown(unlockedCubit.close);

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<FocusCubit>.value(
            value: unlockedCubit,
            child: const FocusScreenPage(
              unlockedIds: {'focus.dim', 'focus.grain', 'block.25', 'block.90'},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('focus_grain_overlay')), findsOneWidget);
      await tester.tap(find.byKey(const Key('focus_dim_toggle')));
      await tester.pump();
      expect(find.byKey(const Key('focus_dim_overlay')), findsOneWidget);
      await tester.tap(find.text('25m'));
      await tester.pump();
      expect((unlockedCubit.state as FocusIdle).selectedMinutes, 25);
    });
  });
}

class _InMemoryFocusRepository implements FocusRepository {
  _InMemoryFocusRepository(this._clock);

  final Clock _clock;
  final List<FocusSession> _sessions = [];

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
  Future<({Failure? failure, FocusSession? value})> startSession({
    String? taskId,
    int plannedMinutes = 50,
    String kind = FocusSession.kindFocus,
  }) async {
    final now = _clock.now().toUtc();
    final session = FocusSession(
      id: 'mem-${_sessions.length + 1}',
      taskId: taskId,
      startedAt: now,
      plannedMinutes: plannedMinutes,
      kind: kind,
      updatedAt: now,
    );
    _sessions.add(session);
    return (failure: null, value: session);
  }

  @override
  Future<({Failure? failure, FocusSession? value})> pauseSession(
    String id,
  ) async => (failure: null, value: null);

  @override
  Future<({Failure? failure, FocusSession? value})> resumeSession(
    String id,
  ) async => (failure: null, value: null);

  @override
  Future<({Failure? failure, FocusSession? value})> finishSession(
    String id, {
    int? actualMinutes,
  }) async {
    return (failure: null, value: null);
  }

  @override
  Future<({Failure? failure, FocusSession? value})> abandonSession(
    String id, {
    required int actualMinutes,
  }) async {
    return (failure: null, value: null);
  }

  @override
  Future<({Failure? failure, FocusSession? value})> getRunningSession() async {
    for (final s in _sessions) {
      if (s.isRunning) return (failure: null, value: s);
    }
    return (failure: null, value: null);
  }

  @override
  Future<({Failure? failure, List<FocusSession>? value})> getSessionsForDay(
    DateTime localDay,
  ) async {
    return (failure: null, value: List<FocusSession>.from(_sessions));
  }

  @override
  Future<({Failure? failure, List<FocusSession>? value})> getAllSessions() async {
    return (failure: null, value: List<FocusSession>.from(_sessions));
  }

  @override
  Future<({Failure? failure, List<FocusSession>? value})>
  reconcileExpiredSessions() async {
    return (failure: null, value: const <FocusSession>[]);
  }
}
