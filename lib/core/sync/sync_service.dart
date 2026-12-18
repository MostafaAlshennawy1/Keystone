import 'dart:async';

import '../../features/tasks/data/datasources/task_local_datasource.dart';
import '../../features/tasks/data/datasources/task_remote_datasource.dart';
import '../errors/exceptions.dart';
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
    this.errorMessage,
  });

  final int pushedCount;
  final int pulledCount;
  final int deletedLocallyCount;
  final int failedCount;
  final bool skipped;
  final String? errorMessage;
}

/// Coordinates offline-first Push/Pull synchronization between
/// [TaskLocalDataSource] and [TaskRemoteDataSource].
class SyncService {
  SyncService({
    required TaskLocalDataSource localDataSource,
    required TaskRemoteDataSource remoteDataSource,
    required NetworkInfo networkInfo,
    Future<bool> Function()? canSync,
  }) : _localDataSource = localDataSource,
       _remoteDataSource = remoteDataSource,
       _networkInfo = networkInfo,
       _canSync = canSync;

  final TaskLocalDataSource _localDataSource;
  final TaskRemoteDataSource _remoteDataSource;
  final NetworkInfo _networkInfo;
  final Future<bool> Function()? _canSync;

  final StreamController<void> _syncController =
      StreamController<void>.broadcast();
  final StreamController<SyncStatus> _statusController =
      StreamController<SyncStatus>.broadcast();

  StreamSubscription<bool>? _connectivitySubscription;
  Timer? _scheduleTimer;
  bool _isSyncing = false;
  String? _lastErrorMessage;

  /// How long mutation-triggered syncs coalesce before running, so a burst
  /// of edits (typing, bulk import) produces one sync cycle, not many.
  static const Duration _syncDebounce = Duration(milliseconds: 1500);

  /// Max concurrent push requests; bounds latency without unbounded fan-out.
  static const int _maxConcurrentPushes = 4;

  /// Emits whenever a sync cycle completes successfully.
  Stream<void> get onSyncCompleted => _syncController.stream;

  /// Emits [SyncStatus] transitions (`idle`, `syncing`, `error`).
  Stream<SyncStatus> get onStatusChanged => _statusController.stream;

  /// Most recent user-facing error from a failed sync cycle, cleared on the
  /// next sync attempt.
  String? get lastErrorMessage => _lastErrorMessage;

  /// Subscribes to connectivity changes and triggers [syncAll] on reconnect.
  void startListening() {
    _connectivitySubscription ??= _networkInfo.onStatusChange.listen((
      isConnected,
    ) {
      if (isConnected) {
        scheduleSync();
      }
    });
  }

  /// Debounced sync entry point for frequent local mutations. Repeated calls
  /// coalesce into one cycle; if a cycle is already running when the timer
  /// fires, it retries shortly after instead of dropping the trigger.
  void scheduleSync() {
    if (_syncController.isClosed) return;
    _scheduleTimer?.cancel();
    _scheduleTimer = Timer(_syncDebounce, _onScheduleTimer);
  }

  void _onScheduleTimer() {
    _scheduleTimer = null;
    if (_isSyncing) {
      _scheduleTimer = Timer(
        const Duration(milliseconds: 300),
        _onScheduleTimer,
      );
      return;
    }
    unawaited(syncAll());
  }

  /// Runs a full Push -> Pull -> Remote Deletion Reconciliation cycle.
  ///
  /// Uses an in-flight [_isSyncing] mutex so concurrent triggers coalesce
  /// cleanly without overlapping sync loops.
  /// [forceFullSync] pulls the full remote snapshot (and runs remote-deletion
  /// reconciliation); otherwise the pull is limited to rows changed since the
  /// persisted watermark.
  Future<SyncResult> syncAll({bool forceFullSync = false}) async {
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

      if (_canSync != null && !await _canSync()) {
        return const SyncResult(skipped: true);
      }

      _lastErrorMessage = null;
      _emitStatus(SyncStatus.syncing);

      // Push Phase: process pending rows in bounded-concurrency chunks so one
      // failure does not block remaining queued mutations, then persist the
      // local bookkeeping in single batch writes instead of one per row.
      final pendingTasks = await _localDataSource.getPendingSyncTasks();
      final syncedIds = <String>[];
      final deletedIds = <String>[];
      String? firstPushError;
      for (
        var start = 0;
        start < pendingTasks.length;
        start += _maxConcurrentPushes
      ) {
        final end = start + _maxConcurrentPushes > pendingTasks.length
            ? pendingTasks.length
            : start + _maxConcurrentPushes;
        await Future.wait([
          for (final task in pendingTasks.sublist(start, end))
            () async {
              try {
                if (task.isDeleted) {
                  await _remoteDataSource.deleteTask(task.id);
                  deletedIds.add(task.id);
                } else {
                  await _remoteDataSource.upsertTask(task);
                  syncedIds.add(task.id);
                }
              } catch (e) {
                failedCount++;
                firstPushError ??= _formatError(e);
              }
            }(),
        ]);
      }
      pushedCount = syncedIds.length + deletedIds.length;
      if (syncedIds.isNotEmpty) {
        await _localDataSource.markAsSyncedBatch(syncedIds);
      }
      if (deletedIds.isNotEmpty) {
        await _localDataSource.hardDeleteTasks(deletedIds);
      }

      // Pull Phase: delta pull since the persisted watermark (full snapshot
      // on first sync / manual force), merged with LWW protection.
      final since = forceFullSync
          ? null
          : await _localDataSource.getLastSyncAt();
      final remoteTasks = await _remoteDataSource.fetchTasks(
        updatedSince: since,
      );
      await _localDataSource.reconcileRemoteTasks(remoteTasks);
      pulledCount = remoteTasks.length;

      if (since == null) {
        // Remote Deletion Reconciliation (full snapshots only): remove synced
        // active local rows absent from the remote snapshot, in one batch.
        final remoteIds = remoteTasks.map((t) => t.id).toSet();
        final localSyncedActiveIds = await _localDataSource
            .getSyncedActiveTaskIds();
        final missingIds = [
          for (final localId in localSyncedActiveIds)
            if (!remoteIds.contains(localId)) localId,
        ];
        if (missingIds.isNotEmpty) {
          await _localDataSource.hardDeleteTasks(missingIds);
          deletedLocallyCount = missingIds.length;
        }
      }

      if (remoteTasks.isNotEmpty) {
        var newest = remoteTasks.first.updatedAt;
        for (final task in remoteTasks) {
          if (task.updatedAt.isAfter(newest)) newest = task.updatedAt;
        }
        await _localDataSource.setLastSyncAt(newest);
      }

      if (failedCount > 0) {
        _lastErrorMessage = firstPushError ?? 'Some changes failed to sync.';
        _emitStatus(SyncStatus.error);
      } else {
        _emitStatus(SyncStatus.idle);
        _emitSyncCompleted();
      }

      return SyncResult(
        pushedCount: pushedCount,
        pulledCount: pulledCount,
        deletedLocallyCount: deletedLocallyCount,
        failedCount: failedCount,
        errorMessage: _lastErrorMessage,
      );
    } catch (e) {
      _lastErrorMessage = _formatError(e);
      _emitStatus(SyncStatus.error);
      return SyncResult(
        pushedCount: pushedCount,
        failedCount: failedCount + 1,
        errorMessage: _lastErrorMessage,
      );
    } finally {
      _isSyncing = false;
    }
  }

  String _formatError(Object error) {
    if (error is UnauthorizedException) {
      return error.message;
    }
    if (error is ServerException) {
      final code = error.statusCode;
      return code != null
          ? 'Sync failed ($code): ${error.message}'
          : 'Sync failed: ${error.message}';
    }
    if (error is CacheException) {
      return 'Local storage error: ${error.message}';
    }
    final text = error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
    return 'Sync failed: $text';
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
    _scheduleTimer?.cancel();
    _scheduleTimer = null;
    await _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    await _syncController.close();
    await _statusController.close();
  }
}
