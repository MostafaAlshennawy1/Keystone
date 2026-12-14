import 'dart:async';

import '../../features/tasks/data/datasources/task_local_datasource.dart';
import '../../features/tasks/data/datasources/task_remote_datasource.dart';
import '../network/network_info.dart';

/// Current synchronization state emitted by [SyncService].
enum SyncStatus { idle, syncing, error }

/// Summary of a single [SyncService.syncAll] execution.
class SyncResult {
  const SyncResult({
    this.pushedCount = 0,
    this.pulledCount = 0,
    this.deletedLocallyCount = 0,
    this.failedCount = 0,
    this.skipped = false,
  });

  final int pushedCount;
  final int pulledCount;
  final int deletedLocallyCount;
  final int failedCount;
  final bool skipped;
}

/// Coordinates offline-first Push/Pull synchronization between
/// [TaskLocalDataSource] and [TaskRemoteDataSource].
class SyncService {
  SyncService({
    required TaskLocalDataSource localDataSource,
    required TaskRemoteDataSource remoteDataSource,
    required NetworkInfo networkInfo,
  })  : _localDataSource = localDataSource,
        _remoteDataSource = remoteDataSource,
        _networkInfo = networkInfo;

  final TaskLocalDataSource _localDataSource;
  final TaskRemoteDataSource _remoteDataSource;
  final NetworkInfo _networkInfo;

  final StreamController<void> _syncController =
      StreamController<void>.broadcast();
  final StreamController<SyncStatus> _statusController =
      StreamController<SyncStatus>.broadcast();

  StreamSubscription<bool>? _connectivitySubscription;
  bool _isSyncing = false;

  /// Emits whenever a sync cycle completes successfully.
  Stream<void> get onSyncCompleted => _syncController.stream;

  /// Emits [SyncStatus] transitions (`idle`, `syncing`, `error`).
  Stream<SyncStatus> get onStatusChanged => _statusController.stream;

  /// Subscribes to connectivity changes and triggers [syncAll] on reconnect.
  void startListening() {
    _connectivitySubscription ??= _networkInfo.onStatusChange.listen(
      (isConnected) {
        if (isConnected) {
          syncAll();
        }
      },
    );
  }

  /// Runs a full Push -> Pull -> Remote Deletion Reconciliation cycle.
  ///
  /// Uses an in-flight [_isSyncing] mutex so concurrent triggers coalesce
  /// cleanly without overlapping sync loops.
  Future<SyncResult> syncAll() async {
    if (_isSyncing) {
      return const SyncResult(skipped: true);
    }

    _isSyncing = true;
    var pushedCount = 0;
    var pulledCount = 0;
    var deletedLocallyCount = 0;
    var failedCount = 0;

    try {
      if (!await _networkInfo.isConnected) {
        return const SyncResult(skipped: true);
      }

      _emitStatus(SyncStatus.syncing);

      // Push Phase: process each pending row independently so one failure
      // does not block remaining queued mutations.
      final pendingTasks = await _localDataSource.getPendingSyncTasks();
      for (final task in pendingTasks) {
        try {
          if (task.isDeleted) {
            await _remoteDataSource.deleteTask(task.id);
            await _localDataSource.hardDeleteTask(task.id);
          } else {
            await _remoteDataSource.upsertTask(task);
            await _localDataSource.markAsSynced(task.id);
          }
          pushedCount++;
        } catch (_) {
          failedCount++;
        }
      }

      // Pull Phase: merge remote snapshot with LWW protection for unsynced rows.
      final remoteTasks = await _remoteDataSource.fetchTasks();
      await _localDataSource.reconcileRemoteTasks(remoteTasks);
      pulledCount = remoteTasks.length;

      // Remote Deletion Reconciliation: remove synced active local rows absent
      // from the remote snapshot.
      final remoteIds = remoteTasks.map((t) => t.id).toSet();
      final localSyncedActiveIds =
          await _localDataSource.getSyncedActiveTaskIds();
      for (final localId in localSyncedActiveIds) {
        if (!remoteIds.contains(localId)) {
          await _localDataSource.hardDeleteTask(localId);
          deletedLocallyCount++;
        }
      }

      _emitStatus(SyncStatus.idle);
      _emitSyncCompleted();

      return SyncResult(
        pushedCount: pushedCount,
        pulledCount: pulledCount,
        deletedLocallyCount: deletedLocallyCount,
        failedCount: failedCount,
      );
    } catch (_) {
      _emitStatus(SyncStatus.error);
      return SyncResult(
        pushedCount: pushedCount,
        failedCount: failedCount + 1,
      );
    } finally {
      _isSyncing = false;
    }
  }

  void _emitStatus(SyncStatus status) {
    if (!_statusController.isClosed) {
      _statusController.add(status);
    }
  }

  void _emitSyncCompleted() {
    if (!_syncController.isClosed) {
      _syncController.add(null);
    }
  }

  /// Cancels connectivity listeners and closes stream controllers.
  Future<void> dispose() async {
    await _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    await _syncController.close();
    await _statusController.close();
  }
}
