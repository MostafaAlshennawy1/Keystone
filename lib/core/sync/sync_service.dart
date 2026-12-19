import 'dart:async';

import '../../features/tasks/data/datasources/task_local_datasource.dart';
import '../../features/tasks/domain/entities/task_entity.dart';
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

/// Emitted after a sync cycle. [syncedTaskVersions] maps each successfully
/// pushed task id to the local `updatedAt` snapshot that was sent, so the UI
/// can flip `isSynced` only when the row has not changed mid-flight.
class SyncCompletionEvent {
  const SyncCompletionEvent({
    required this.hasRemoteChanges,
    this.syncedTaskVersions = const {},
  });

  final bool hasRemoteChanges;
  final Map<String, DateTime> syncedTaskVersions;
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

  final StreamController<SyncCompletionEvent> _syncController =
      StreamController<SyncCompletionEvent>.broadcast();
  final StreamController<SyncStatus> _statusController =
      StreamController<SyncStatus>.broadcast();

  StreamSubscription<bool>? _connectivitySubscription;
  Timer? _scheduleTimer;
  bool _isSyncing = false;
  String? _lastErrorMessage;
  int _sessionEpoch = 0;
  bool _isStopped = false;
  Future<SyncResult>? _activeSyncFuture;

  /// Versions (`id|updatedAt`) that permanently failed (400/422) this session.
  /// A user edit produces a new version key and retries automatically.
  final Set<String> _permanentlyFailedVersions = {};

  /// How long mutation-triggered syncs coalesce before running, so a burst
  /// of edits (typing, bulk import) produces one sync cycle, not many.
  static const Duration _syncDebounce = Duration(milliseconds: 1500);

  /// Max concurrent push requests; bounds latency without unbounded fan-out.
  static const int _maxConcurrentPushes = 4;

  /// Emits whenever a sync cycle completes successfully.
  Stream<SyncCompletionEvent> get onSyncCompleted => _syncController.stream;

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
    if (_syncController.isClosed || _isStopped) return;
    _scheduleTimer?.cancel();
    _scheduleTimer = Timer(_syncDebounce, _onScheduleTimer);
  }

  void _onScheduleTimer() {
    _scheduleTimer = null;
    if (_isStopped || _syncController.isClosed) return;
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
  Future<SyncResult> syncAll({bool forceFullSync = false}) {
    if (_isSyncing || _isStopped) {
      return Future.value(const SyncResult(skipped: true));
    }
    final epoch = _sessionEpoch;
    final future = _runSyncAll(epoch: epoch, forceFullSync: forceFullSync);
    _activeSyncFuture = future;
    return future.whenComplete(() {
      if (identical(_activeSyncFuture, future)) {
        _activeSyncFuture = null;
      }
    });
  }

  /// Resumes scheduling after a fresh sign-in.
  void resume() {
    _isStopped = false;
  }

  /// Invalidates pending timers and in-flight sync work without closing the
  /// stream controllers (the service survives sign-out). Late results from an
  /// older epoch are dropped before touching SQLite.
  Future<void> cancelAndReset({
    Duration timeout = const Duration(seconds: 3),
  }) async {
    _isStopped = true;
    _sessionEpoch++;
    _scheduleTimer?.cancel();
    _scheduleTimer = null;
    await _connectivitySubscription?.cancel();
    _connectivitySubscription = null;

    final inFlight = _activeSyncFuture;
    if (inFlight != null) {
      try {
        await inFlight.timeout(timeout);
      } catch (_) {
        // Timeout or failure: the epoch guard blocks late writes.
      }
    }
  }

  bool _isStale(int epoch) => _isStopped || epoch != _sessionEpoch;

  Future<SyncResult> _runSyncAll({
    required int epoch,
    bool forceFullSync = false,
  }) async {
    if (_isStale(epoch)) {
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
      if (_isStale(epoch)) return const SyncResult(skipped: true);

      if (_canSync != null && !await _canSync()) {
        return const SyncResult(skipped: true);
      }
      if (_isStale(epoch)) return const SyncResult(skipped: true);

      _lastErrorMessage = null;
      _emitStatus(SyncStatus.syncing);

      // Push Phase: process pending rows in bounded-concurrency chunks so one
      // failure does not block remaining queued mutations, then persist the
      // local bookkeeping in single batch writes instead of one per row.
      final pendingTasks = await _localDataSource.getPendingSyncTasks();
      if (_isStale(epoch)) return const SyncResult(skipped: true);
      final syncedTaskVersions = <String, DateTime>{};
      final deletedTaskVersions = <String, DateTime>{};
      String? firstPushError;
      var authAborted = false;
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
              final versionKey = _versionKey(task);
              if (_permanentlyFailedVersions.contains(versionKey)) return;
              try {
                if (task.isDeleted) {
                  await _remoteDataSource.deleteTask(task.id);
                  deletedTaskVersions[task.id] = task.updatedAt;
                } else {
                  await _remoteDataSource.upsertTask(task);
                  syncedTaskVersions[task.id] = task.updatedAt;
                }
              } on UnauthorizedException catch (e) {
                authAborted = true;
                failedCount++;
                firstPushError ??= _formatError(e);
              } on ServerException catch (e) {
                final code = e.statusCode;
                if (code == 401) {
                  authAborted = true;
                  failedCount++;
                  firstPushError ??= _formatError(e);
                } else if (task.isDeleted && code == 404) {
                  // Already gone remotely; finish the local delete.
                  deletedTaskVersions[task.id] = task.updatedAt;
                } else if (code == 400 || code == 422) {
                  _permanentlyFailedVersions.add(versionKey);
                  failedCount++;
                  firstPushError ??= _formatError(e);
                } else {
                  // Transient (408/429/5xx): retry on the next sync cycle.
                  failedCount++;
                  firstPushError ??= _formatError(e);
                }
              } catch (e) {
                failedCount++;
                firstPushError ??= _formatError(e);
              }
            }(),
        ]);
        if (authAborted) break;
      }
      if (_isStale(epoch)) return const SyncResult(skipped: true);
      pushedCount = syncedTaskVersions.length + deletedTaskVersions.length;
      if (syncedTaskVersions.isNotEmpty) {
        await _localDataSource.markAsSyncedBatch(syncedTaskVersions);
      }
      if (deletedTaskVersions.isNotEmpty) {
        await _localDataSource.hardDeleteTasks(deletedTaskVersions);
      }

      if (authAborted) {
        _lastErrorMessage = firstPushError ?? 'Authentication expired.';
        _emitStatus(SyncStatus.error);
        _emitSyncCompleted(
          SyncCompletionEvent(
            hasRemoteChanges: false,
            syncedTaskVersions: Map.unmodifiable(syncedTaskVersions),
          ),
        );
        return SyncResult(
          pushedCount: pushedCount,
          failedCount: failedCount,
          errorMessage: _lastErrorMessage,
        );
      }

      // Pull Phase: delta pull since the persisted watermark (full snapshot
      // on first sync / manual force), merged with LWW protection.
      final since = forceFullSync
          ? null
          : await _localDataSource.getLastSyncAt();
      final remoteTasks = await _remoteDataSource.fetchTasks(
        updatedSince: since,
      );
      if (_isStale(epoch)) return const SyncResult(skipped: true);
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
          final localVersions = await _localDataSource
              .getSyncedActiveTaskVersions(missingIds);
          await _localDataSource.hardDeleteTasks(localVersions);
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
      if (_isStale(epoch)) return const SyncResult(skipped: true);

      if (failedCount > 0) {
        _lastErrorMessage = firstPushError ?? 'Some changes failed to sync.';
        _emitStatus(SyncStatus.error);
      } else {
        _emitStatus(SyncStatus.idle);
        _emitSyncCompleted(
          SyncCompletionEvent(
            hasRemoteChanges: remoteTasks.isNotEmpty,
            syncedTaskVersions: Map.unmodifiable(syncedTaskVersions),
          ),
        );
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

  void _emitSyncCompleted(SyncCompletionEvent event) {
    if (!_syncController.isClosed) {
      _syncController.add(event);
    }
  }

  static String _versionKey(TaskEntity task) =>
      '${task.id}|${task.updatedAt.toUtc().toIso8601String()}';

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
