import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:syncpulse/core/network/network_info.dart';
import 'package:syncpulse/core/sync/sync_service.dart';
import 'package:syncpulse/features/tasks/presentation/cubit/sync_cubit.dart';
import 'package:syncpulse/features/tasks/presentation/cubit/sync_state.dart';

class MockSyncService extends Mock implements SyncService {}

class MockNetworkInfo extends Mock implements NetworkInfo {}

void main() {
  late MockSyncService mockSyncService;
  late MockNetworkInfo mockNetworkInfo;
  late StreamController<bool> connectivityController;
  late StreamController<SyncStatus> statusController;
  late StreamController<SyncCompletionEvent> syncCompletedController;

  setUp(() {
    mockSyncService = MockSyncService();
    mockNetworkInfo = MockNetworkInfo();
    connectivityController = StreamController<bool>.broadcast();
    statusController = StreamController<SyncStatus>.broadcast();
    syncCompletedController = StreamController<SyncCompletionEvent>.broadcast();

    when(
      () => mockNetworkInfo.onStatusChange,
    ).thenAnswer((_) => connectivityController.stream);
    when(
      () => mockSyncService.onStatusChanged,
    ).thenAnswer((_) => statusController.stream);
    when(
      () => mockSyncService.onSyncCompleted,
    ).thenAnswer((_) => syncCompletedController.stream);
    when(() => mockSyncService.startListening()).thenReturn(null);
    when(
      () => mockSyncService.syncAll(),
    ).thenAnswer((_) async => const SyncResult());
    when(
      () => mockSyncService.syncAll(forceFullSync: true),
    ).thenAnswer((_) async => const SyncResult());
  });

  tearDown(() async {
    await connectivityController.close();
    await statusController.close();
    await syncCompletedController.close();
  });

  SyncCubit buildCubit() =>
      SyncCubit(syncService: mockSyncService, networkInfo: mockNetworkInfo);

  group('SyncCubit', () {
    test('initial state has isOnline=true and status=SyncStatus.idle', () {
      final cubit = buildCubit();
      expect(cubit.state, const SyncState());
      cubit.close();
    });

    group('init', () {
      blocTest<SyncCubit, SyncState>(
        'emits online state, starts listening, and triggers initial syncAll() when online',
        setUp: () {
          when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
        },
        build: buildCubit,
        seed: () => const SyncState(isOnline: false),
        act: (cubit) => cubit.init(),
        expect: () => const [SyncState(isOnline: true)],
        verify: (_) {
          verify(() => mockNetworkInfo.isConnected).called(1);
          verify(() => mockSyncService.startListening()).called(1);
          verify(() => mockSyncService.syncAll()).called(1);
        },
      );

      blocTest<SyncCubit, SyncState>(
        'emits offline state, starts listening, and does NOT call syncAll() when offline',
        setUp: () {
          when(
            () => mockNetworkInfo.isConnected,
          ).thenAnswer((_) async => false);
        },
        build: buildCubit,
        act: (cubit) => cubit.init(),
        expect: () => const [SyncState(isOnline: false)],
        verify: (_) {
          verify(() => mockNetworkInfo.isConnected).called(1);
          verify(() => mockSyncService.startListening()).called(1);
          verifyNever(() => mockSyncService.syncAll());
        },
      );
    });

    group('stream updates', () {
      blocTest<SyncCubit, SyncState>(
        'onStatusChanged and onSyncCompleted update status, errorMessage, clearError, and lastSyncedAt',
        setUp: () {
          when(
            () => mockNetworkInfo.isConnected,
          ).thenAnswer((_) async => false);
        },
        build: buildCubit,
        act: (cubit) async {
          await cubit.init();

          statusController.add(SyncStatus.syncing);
          await Future<void>.delayed(Duration.zero);

          statusController.add(SyncStatus.error);
          await Future<void>.delayed(Duration.zero);

          statusController.add(SyncStatus.syncing);
          await Future<void>.delayed(Duration.zero);

          statusController.add(SyncStatus.idle);
          await Future<void>.delayed(Duration.zero);

          statusController.add(SyncStatus.error);
          await Future<void>.delayed(Duration.zero);

          statusController.add(SyncStatus.idle);
          syncCompletedController.add(const SyncCompletionEvent(hasRemoteChanges: false));
          await Future<void>.delayed(Duration.zero);
        },
        expect: () => [
          const SyncState(isOnline: false),
          const SyncState(isOnline: false, status: SyncStatus.syncing),
          const SyncState(
            isOnline: false,
            status: SyncStatus.error,
            errorMessage: 'Sync failed. Will retry when online.',
          ),
          const SyncState(
            isOnline: false,
            status: SyncStatus.syncing,
            errorMessage: null,
          ),
          const SyncState(isOnline: false, status: SyncStatus.idle),
          const SyncState(
            isOnline: false,
            status: SyncStatus.error,
            errorMessage: 'Sync failed. Will retry when online.',
          ),
          const SyncState(
            isOnline: false,
            status: SyncStatus.idle,
            errorMessage: 'Sync failed. Will retry when online.',
          ),
          isA<SyncState>()
              .having((s) => s.isOnline, 'isOnline', false)
              .having((s) => s.status, 'status', SyncStatus.idle)
              .having((s) => s.lastSyncedAt, 'lastSyncedAt', isNotNull)
              .having((s) => s.errorMessage, 'errorMessage', isNull),
        ],
      );

      blocTest<SyncCubit, SyncState>(
        'surfaces SyncService.lastErrorMessage when SyncStatus.error is emitted',
        setUp: () {
          when(
            () => mockNetworkInfo.isConnected,
          ).thenAnswer((_) async => true);
          when(() => mockSyncService.lastErrorMessage).thenReturn(
            'Sync failed (403): [42501] permission denied for table tasks',
          );
        },
        build: buildCubit,
        act: (cubit) async {
          await cubit.init();
          statusController.add(SyncStatus.error);
          await Future<void>.delayed(Duration.zero);
        },
        expect: () => const [
          SyncState(isOnline: true),
          SyncState(
            isOnline: true,
            status: SyncStatus.error,
            errorMessage:
                'Sync failed (403): [42501] permission denied for table tasks',
          ),
        ],
      );
    });

    group('triggerSync', () {
      blocTest<SyncCubit, SyncState>(
        'calls syncService.syncAll(forceFullSync: true)',
        build: buildCubit,
        act: (cubit) => cubit.triggerSync(),
        expect: () => const <SyncState>[],
        verify: (_) {
          verify(() => mockSyncService.syncAll(forceFullSync: true)).called(1);
        },
      );
    });

    group('authentication gating', () {
      test(
        'init emits isAuthenticated=false and skips syncAll when checkAuthenticated returns false, then onAuthChanged(true) emits isAuthenticated=true and calls syncAll',
        () async {
          var isAuth = false;
          when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);

          final cubit = SyncCubit(
            syncService: mockSyncService,
            networkInfo: mockNetworkInfo,
            checkAuthenticated: () async => isAuth,
          );
          addTearDown(cubit.close);

          final emitted = <SyncState>[];
          final sub = cubit.stream.listen(emitted.add);
          addTearDown(sub.cancel);

          await cubit.init();
          await pumpEventQueue();

          expect(emitted, const [
            SyncState(isOnline: true, isAuthenticated: false),
          ]);
          verifyNever(() => mockSyncService.syncAll());

          isAuth = true;
          await cubit.onAuthChanged(true);
          await pumpEventQueue();

          expect(emitted, const [
            SyncState(isOnline: true, isAuthenticated: false),
            SyncState(isOnline: true, isAuthenticated: true),
          ]);
          verify(() => mockSyncService.syncAll(forceFullSync: true)).called(1);
        },
      );
    });

    group('reset', () {
      test(
        'cancels stream subscriptions and emits default SyncState()',
        () async {
          when(
            () => mockNetworkInfo.isConnected,
          ).thenAnswer((_) async => false);

          final cubit = buildCubit();
          addTearDown(cubit.close);

          final emitted = <SyncState>[];
          final sub = cubit.stream.listen(emitted.add);
          addTearDown(sub.cancel);

          await cubit.init();
          statusController.add(SyncStatus.error);
          await pumpEventQueue();

          expect(emitted, const [
            SyncState(isOnline: false),
            SyncState(
              isOnline: false,
              status: SyncStatus.error,
              errorMessage: 'Sync failed. Will retry when online.',
            ),
          ]);

          await cubit.reset();
          await pumpEventQueue();

          expect(cubit.state, const SyncState());
          expect(emitted.last, const SyncState());

          final countAfterReset = emitted.length;
          connectivityController.add(false);
          statusController.add(SyncStatus.syncing);
          syncCompletedController.add(const SyncCompletionEvent(hasRemoteChanges: false));
          await pumpEventQueue();

          expect(emitted.length, countAfterReset);
        },
      );
    });
  });
}
