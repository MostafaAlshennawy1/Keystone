import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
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
        when(() => mockLocal.getPendingSyncTasks())
            .thenAnswer((_) async => [activePending, deletedPending]);
        when(() => mockRemote.upsertTask(activePending))
            .thenAnswer((_) async => activePending.copyWith(isSynced: true));
        when(() => mockLocal.markAsSynced('active-1'))
            .thenAnswer((_) async {});
        when(() => mockRemote.deleteTask('deleted-1'))
            .thenAnswer((_) async {});
        when(() => mockLocal.hardDeleteTask('deleted-1'))
            .thenAnswer((_) async {});
        when(() => mockRemote.fetchTasks()).thenAnswer((_) async => []);
        when(() => mockLocal.reconcileRemoteTasks(any()))
            .thenAnswer((_) async {});
        when(() => mockLocal.getSyncedActiveTaskIds())
            .thenAnswer((_) async => []);

        final result = await syncService.syncAll();

        expect(result.skipped, isFalse);
        expect(result.pushedCount, 2);
        expect(result.failedCount, 0);

        verify(() => mockRemote.upsertTask(activePending)).called(1);
        verify(() => mockLocal.markAsSynced('active-1')).called(1);
        verify(() => mockRemote.deleteTask('deleted-1')).called(1);
        verify(() => mockLocal.hardDeleteTask('deleted-1')).called(1);
      },
    );

    test(
      'push error isolation increments failedCount without aborting remaining pending rows',
      () async {
        final failingTask = makeTask(id: 'fail-1', isSynced: false);
        final succeedingTask = makeTask(id: 'ok-2', isSynced: false);

        when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
        when(() => mockLocal.getPendingSyncTasks())
            .thenAnswer((_) async => [failingTask, succeedingTask]);
        when(() => mockRemote.upsertTask(failingTask))
            .thenThrow(Exception('500 Server Error'));
        when(() => mockRemote.upsertTask(succeedingTask))
            .thenAnswer((_) async => succeedingTask.copyWith(isSynced: true));
        when(() => mockLocal.markAsSynced('ok-2')).thenAnswer((_) async {});
        when(() => mockRemote.fetchTasks()).thenAnswer((_) async => []);
        when(() => mockLocal.reconcileRemoteTasks(any()))
            .thenAnswer((_) async {});
        when(() => mockLocal.getSyncedActiveTaskIds())
            .thenAnswer((_) async => []);

        final result = await syncService.syncAll();

        expect(result.skipped, isFalse);
        expect(result.failedCount, 1);
        expect(result.pushedCount, 1);

        verify(() => mockRemote.upsertTask(failingTask)).called(1);
        verifyNever(() => mockLocal.markAsSynced('fail-1'));
        verify(() => mockRemote.upsertTask(succeedingTask)).called(1);
        verify(() => mockLocal.markAsSynced('ok-2')).called(1);
        verify(() => mockRemote.fetchTasks()).called(1);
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
        when(() => mockRemote.fetchTasks())
            .thenAnswer((_) async => remoteTasks);
        when(() => mockLocal.reconcileRemoteTasks(remoteTasks))
            .thenAnswer((_) async {});
        when(() => mockLocal.getSyncedActiveTaskIds())
            .thenAnswer((_) async => ['r-1', 'deleted-remotely']);
        when(() => mockLocal.hardDeleteTask('deleted-remotely'))
            .thenAnswer((_) async {});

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

        verify(() => mockRemote.fetchTasks()).called(1);
        verify(() => mockLocal.reconcileRemoteTasks(remoteTasks)).called(1);
        verify(() => mockLocal.getSyncedActiveTaskIds()).called(1);
        verify(() => mockLocal.hardDeleteTask('deleted-remotely')).called(1);
        verifyNever(() => mockLocal.hardDeleteTask('r-1'));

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
        when(() => mockLocal.getPendingSyncTasks())
            .thenAnswer((_) => firstCallGate.future);
        when(() => mockRemote.fetchTasks()).thenAnswer((_) async => []);
        when(() => mockLocal.reconcileRemoteTasks(any()))
            .thenAnswer((_) async {});
        when(() => mockLocal.getSyncedActiveTaskIds())
            .thenAnswer((_) async => []);

        final firstFuture = syncService.syncAll();
        // Allow first syncAll to pass isConnected and reach getPendingSyncTasks.
        await pumpEventQueue();

        final secondResult = await syncService.syncAll();
        expect(secondResult.skipped, isTrue);

        firstCallGate.complete([]);
        final firstResult = await firstFuture;
        expect(firstResult.skipped, isFalse);

        verify(() => mockLocal.getPendingSyncTasks()).called(1);
        verify(() => mockRemote.fetchTasks()).called(1);
      },
    );
  });
}
