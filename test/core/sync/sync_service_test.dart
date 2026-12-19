import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:syncpulse/core/errors/exceptions.dart';
import 'package:syncpulse/core/network/network_info.dart';
import 'package:syncpulse/core/sync/sync_service.dart';
import 'package:syncpulse/features/tasks/data/datasources/task_local_datasource.dart';
import 'package:syncpulse/features/tasks/data/datasources/task_remote_datasource.dart';
import 'package:syncpulse/features/tasks/data/models/task_model.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';

class MockTaskLocalDataSource extends Mock implements TaskLocalDataSource {}

class MockTaskRemoteDataSource extends Mock implements TaskRemoteDataSource {}

class MockNetworkInfo extends Mock implements NetworkInfo {}

void main() {
  late MockTaskLocalDataSource mockLocal;
  late MockTaskRemoteDataSource mockRemote;
  late MockNetworkInfo mockNetworkInfo;
  late SyncService syncService;

  final baseDate = DateTime.utc(2026, 1, 15, 10, 0);

  TaskModel makeTask({
    required String id,
    String title = 'Task',
    bool isSynced = false,
    bool isDeleted = false,
  }) {
    return TaskModel(
      id: id,
      title: title,
      priority: TaskPriority.medium,
      isCompleted: false,
      isSynced: isSynced,
      isDeleted: isDeleted,
      updatedAt: baseDate,
    );
  }

  setUpAll(() {
    registerFallbackValue(makeTask(id: 'fallback'));
    registerFallbackValue(baseDate);
    registerFallbackValue(<String>[]);
  });

  setUp(() {
    mockLocal = MockTaskLocalDataSource();
    mockRemote = MockTaskRemoteDataSource();
    mockNetworkInfo = MockNetworkInfo();

    syncService = SyncService(
      localDataSource: mockLocal,
      remoteDataSource: mockRemote,
      networkInfo: mockNetworkInfo,
    );

    // Default to a full pull (no watermark) unless a test overrides it.
    when(() => mockLocal.getLastSyncAt()).thenAnswer((_) async => null);
    when(() => mockLocal.setLastSyncAt(any())).thenAnswer((_) async {});
  });

  tearDown(() async {
    await syncService.dispose();
  });

  group('SyncService', () {
    test('skips syncAll when device is offline', () async {
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => false);

      final result = await syncService.syncAll();

      expect(result.skipped, isTrue);
      expect(result.pushedCount, 0);
      expect(result.pulledCount, 0);
      expect(result.failedCount, 0);
      verifyZeroInteractions(mockLocal);
      verifyZeroInteractions(mockRemote);
    });

    test(
      'push phase upserts active pending tasks and deletes soft-deleted pending tasks',
      () async {
        final activePending = makeTask(
          id: 'active-1',
          isSynced: false,
          isDeleted: false,
        );
        final deletedPending = makeTask(
          id: 'deleted-1',
          isSynced: false,
          isDeleted: true,
        );

        when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
        when(
          () => mockLocal.getPendingSyncTasks(),
        ).thenAnswer((_) async => [activePending, deletedPending]);
        when(
          () => mockRemote.upsertTask(activePending),
        ).thenAnswer((_) async => activePending.copyWith(isSynced: true));
        when(() => mockLocal.markAsSyncedBatch(any())).thenAnswer((_) async {});
        when(() => mockRemote.deleteTask('deleted-1')).thenAnswer((_) async {});
        when(() => mockLocal.hardDeleteTasks(any())).thenAnswer((_) async {});
        when(
          () => mockRemote.fetchTasks(updatedSince: any(named: 'updatedSince')),
        ).thenAnswer((_) async => []);
        when(
          () => mockLocal.reconcileRemoteTasks(any()),
        ).thenAnswer((_) async {});
        when(
          () => mockLocal.getSyncedActiveTaskIds(),
        ).thenAnswer((_) async => []);

        final result = await syncService.syncAll();

        expect(result.skipped, isFalse);
        expect(result.pushedCount, 2);
        expect(result.failedCount, 0);

        verify(() => mockRemote.upsertTask(activePending)).called(1);
        expect(
          verify(() => mockLocal.markAsSyncedBatch(captureAny())).captured,
          [
            {'active-1': baseDate},
          ],
        );
        verify(() => mockRemote.deleteTask('deleted-1')).called(1);
        expect(verify(() => mockLocal.hardDeleteTasks(captureAny())).captured, [
          {'deleted-1': baseDate},
        ]);
      },
    );

    test(
      'push error isolation increments failedCount without aborting remaining pending rows',
      () async {
        final failingTask = makeTask(id: 'fail-1', isSynced: false);
        final succeedingTask = makeTask(id: 'ok-2', isSynced: false);

        when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
        when(
          () => mockLocal.getPendingSyncTasks(),
        ).thenAnswer((_) async => [failingTask, succeedingTask]);
        when(
          () => mockRemote.upsertTask(failingTask),
        ).thenThrow(Exception('500 Server Error'));
        when(
          () => mockRemote.upsertTask(succeedingTask),
        ).thenAnswer((_) async => succeedingTask.copyWith(isSynced: true));
        when(() => mockLocal.markAsSyncedBatch(any())).thenAnswer((_) async {});
        when(
          () => mockRemote.fetchTasks(updatedSince: any(named: 'updatedSince')),
        ).thenAnswer((_) async => []);
        when(
          () => mockLocal.reconcileRemoteTasks(any()),
        ).thenAnswer((_) async {});
        when(
          () => mockLocal.getSyncedActiveTaskIds(),
        ).thenAnswer((_) async => []);

        final result = await syncService.syncAll();

        expect(result.skipped, isFalse);
        expect(result.failedCount, 1);
        expect(result.pushedCount, 1);
        expect(result.errorMessage, contains('500 Server Error'));
        expect(syncService.lastErrorMessage, contains('500 Server Error'));

        verify(() => mockRemote.upsertTask(failingTask)).called(1);
        verify(() => mockRemote.upsertTask(succeedingTask)).called(1);
        expect(
          verify(() => mockLocal.markAsSyncedBatch(captureAny())).captured,
          [
            {'ok-2': baseDate},
          ],
        );
        verify(
          () => mockRemote.fetchTasks(updatedSince: any(named: 'updatedSince')),
        ).called(1);
      },
    );

    test(
      'pull phase reconciles remote tasks, hard-deletes missing synced local IDs, and emits status/completion events',
      () async {
        final remoteTasks = [
          makeTask(id: 'r-1', isSynced: true),
          makeTask(id: 'r-2', isSynced: true),
        ];

        when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
        when(() => mockLocal.getPendingSyncTasks()).thenAnswer((_) async => []);
        when(
          () => mockRemote.fetchTasks(updatedSince: any(named: 'updatedSince')),
        ).thenAnswer((_) async => remoteTasks);
        when(
          () => mockLocal.reconcileRemoteTasks(remoteTasks),
        ).thenAnswer((_) async {});
        when(
          () => mockLocal.getSyncedActiveTaskIds(),
        ).thenAnswer((_) async => ['r-1', 'deleted-remotely']);
        when(
          () => mockLocal.getSyncedActiveTaskVersions(['deleted-remotely']),
        ).thenAnswer((_) async => {'deleted-remotely': baseDate});
        when(() => mockLocal.hardDeleteTasks(any())).thenAnswer((_) async {});

        final statuses = <SyncStatus>[];
        var completedEvents = 0;
        final statusSub = syncService.onStatusChanged.listen(statuses.add);
        final completedSub = syncService.onSyncCompleted.listen((_) {
          completedEvents++;
        });

        final result = await syncService.syncAll();
        await pumpEventQueue();

        expect(result.skipped, isFalse);
        expect(result.pulledCount, 2);
        expect(result.deletedLocallyCount, 1);
        expect(result.failedCount, 0);

        verify(
          () => mockRemote.fetchTasks(updatedSince: any(named: 'updatedSince')),
        ).called(1);
        verify(() => mockLocal.reconcileRemoteTasks(remoteTasks)).called(1);
        verify(() => mockLocal.getSyncedActiveTaskIds()).called(1);
        expect(verify(() => mockLocal.hardDeleteTasks(captureAny())).captured, [
          {'deleted-remotely': baseDate},
        ]);

        expect(statuses, [SyncStatus.syncing, SyncStatus.idle]);
        expect(completedEvents, 1);

        await statusSub.cancel();
        await completedSub.cancel();
      },
    );

    test(
      'overlapping syncAll calls hit _isSyncing mutex and second call returns skipped: true',
      () async {
        final firstCallGate = Completer<List<TaskModel>>();

        when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
        when(
          () => mockLocal.getPendingSyncTasks(),
        ).thenAnswer((_) => firstCallGate.future);
        when(
          () => mockRemote.fetchTasks(updatedSince: any(named: 'updatedSince')),
        ).thenAnswer((_) async => []);
        when(
          () => mockLocal.reconcileRemoteTasks(any()),
        ).thenAnswer((_) async {});
        when(
          () => mockLocal.getSyncedActiveTaskIds(),
        ).thenAnswer((_) async => []);

        final firstFuture = syncService.syncAll();
        // Allow first syncAll to pass isConnected and reach getPendingSyncTasks.
        await pumpEventQueue();

        final secondResult = await syncService.syncAll();
        expect(secondResult.skipped, isTrue);

        firstCallGate.complete([]);
        final firstResult = await firstFuture;
        expect(firstResult.skipped, isFalse);

        verify(() => mockLocal.getPendingSyncTasks()).called(1);
        verify(
          () => mockRemote.fetchTasks(updatedSince: any(named: 'updatedSince')),
        ).called(1);
      },
    );

    test(
      'skips syncAll when canSync returns false without calling local or remote',
      () async {
        final gatedSyncService = SyncService(
          localDataSource: mockLocal,
          remoteDataSource: mockRemote,
          networkInfo: mockNetworkInfo,
          canSync: () async => false,
        );
        addTearDown(gatedSyncService.dispose);

        when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);

        final result = await gatedSyncService.syncAll();

        expect(result.skipped, isTrue);
        expect(result.pushedCount, 0);
        expect(result.pulledCount, 0);
        expect(result.failedCount, 0);
        verify(() => mockNetworkInfo.isConnected).called(1);
        verifyZeroInteractions(mockLocal);
        verifyZeroInteractions(mockRemote);
      },
    );

    test(
      'captures ServerException statusCode and message on pull failure and emits SyncStatus.error',
      () async {
        when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
        when(() => mockLocal.getPendingSyncTasks()).thenAnswer((_) async => []);
        when(
          () => mockRemote.fetchTasks(updatedSince: any(named: 'updatedSince')),
        ).thenThrow(
          const ServerException(
            statusCode: 403,
            message: '[42501] permission denied for table tasks',
          ),
        );

        final statuses = <SyncStatus>[];
        final sub = syncService.onStatusChanged.listen(statuses.add);
        addTearDown(sub.cancel);

        final result = await syncService.syncAll();
        await pumpEventQueue();

        expect(result.failedCount, 1);
        expect(
          result.errorMessage,
          'Sync failed (403): [42501] permission denied for table tasks',
        );
        expect(syncService.lastErrorMessage, result.errorMessage);
        expect(statuses, [SyncStatus.syncing, SyncStatus.error]);
      },
    );
  });
}
