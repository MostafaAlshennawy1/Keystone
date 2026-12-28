import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/core/sync/synced_row_engine.dart';
import 'package:syncpulse/core/time/clock.dart';
import 'package:syncpulse/features/focus/data/repositories/focus_repository_impl.dart';
import 'package:syncpulse/features/focus/domain/entities/focus_session.dart';
import 'package:syncpulse/features/focus/presentation/cubit/focus_cubit.dart';
import 'package:syncpulse/features/focus/presentation/cubit/focus_state.dart';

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

  test('startBlock, abandonBlock records real elapsed minutes', () async {
    await cubit.startBlock(taskId: 't-1', plannedMinutes: 50);
    expect(cubit.state, isA<FocusRunning>());

    clock.advance(const Duration(minutes: 22));
    await cubit.abandonBlock();
    expect(cubit.state, const FocusIdle(todayFocusedMinutes: 22));

    final all = (await repo.getAllSessions()).value!;
    expect(all, hasLength(1));
    expect(all.first.status, FocusSession.statusAbandoned);
    expect(all.first.actualMinutes, 22);
    expect(all.first.taskId, 't-1');
  });

  test('reconcileExpiredSessions abandons overdue block at plannedEndAt without granting full credit', () async {
    final started = (await repo.startSession(plannedMinutes: 50)).value!;
    clock.advance(const Duration(minutes: 65));

    final reconciled = (await repo.reconcileExpiredSessions()).value!;
    expect(reconciled, hasLength(1));
    expect(reconciled.first.id, started.id);
    expect(reconciled.first.status, FocusSession.statusAbandoned);
    expect(reconciled.first.actualMinutes, 0);
    expect(reconciled.first.endedAt, started.plannedEndAt);
  });

  test('startSession rejects a second concurrent running session', () async {
    final first = await repo.startSession(plannedMinutes: 50);
    expect(first.failure, isNull);
    final second = await repo.startSession(plannedMinutes: 25);
    expect(second.failure, isNotNull);
  });
}
