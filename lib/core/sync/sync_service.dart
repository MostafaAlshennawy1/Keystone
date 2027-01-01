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

  /// Versions (`id|updatedAt`) that permanently failed (400/403/404/422) this
  /// session. A user edit produces a new version key and retries automatically.
  final Set<String> _permanentlyFailedVersions = {};

  /// Exponential-backoff retry state for conflict (409) versions.
  final Map<String, int> _conflictRetryAttempts = {};
  final Map<String, DateTime> _conflictNextRetryAt = {};
  static const int _maxConflictRetries = 3;

  bool _lastPullIncomplete = false;

  /// True when the latest pull cycle failed or aborted early (e.g. 401/network).
  bool get lastPullIncomplete => _lastPullIncomplete;

  /// Task version keys that exhausted automatic conflict retries and need a
  /// manual retry trigger from the UI.
  Set<String> get stuckVersionKeys => Set.unmodifiable({
    for (final entry in _conflictRetryAttempts.entries)
      if (entry.value >= _maxConflictRetries) entry.key,
  });

  /// Clears conflict retry counters/backoff so stuck tasks retry on next sync.
  void resetConflictRetries() {
    _conflictRetryAttempts.clear();
    _conflictNextRetryAt.clear();
  }

  /// How long mutation-triggered syncs coalesce before running, so a burst
  /// of edits (typing, bulk import) produces one sync cycle, not many.
  static const Duration _syncDebounce = Duration(milliseconds: 1500);

  /// Max concurrent push requests; bounds latency without unbounded fan-out.
  static const int _maxConcurrentPushes = 16;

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
    _permanentlyFailedVersions.clear();
    _conflictRetryAttempts.clear();
    _conflictNextRetryAt.clear();
    _lastPullIncomplete = false;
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
      // Push Phase: process pending rows (including tombstones) in
      // bounded-concurrency chunks, then mark synced in one batch.
      final pendingTasks = await _localDataSource.getPendingSyncTasks();
      if (_isStale(epoch)) return const SyncResult(skipped: true);
      final syncedTaskVersions = <String, DateTime>{};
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
        final chunkSynced = <String, DateTime>{};
        await Future.wait([
          for (final task in pendingTasks.sublist(start, end))
            () async {
              final versionKey = _versionKey(task);
              if (_permanentlyFailedVersions.contains(versionKey)) return;
              final nextRetry = _conflictNextRetryAt[versionKey];
              if (nextRetry != null && DateTime.now().isBefore(nextRetry)) {
                return;
              }
              try {
                // Both live rows and tombstones (is_deleted = true) upsert so
                // deletions propagate to all devices and never vanish silently.
                await _remoteDataSource.upsertTask(task);
                chunkSynced[task.id] = task.updatedAt;
                syncedTaskVersions[task.id] = task.updatedAt;
                _conflictRetryAttempts.remove(versionKey);
                _conflictNextRetryAt.remove(versionKey);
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
                } else if (code == 409) {
                  // Conflict: retry with exponential backoff up to max attempts
                  // instead of parking forever; pull phase will reconcile newer
                  // remote state over unsynced non-deleted rows.
                  final attempts = (_conflictRetryAttempts[versionKey] ?? 0) + 1;
                  _conflictRetryAttempts[versionKey] = attempts;
                  if (attempts < _maxConflictRetries) {
                    final delaySec = 30 * (1 << (attempts - 1));
                    _conflictNextRetryAt[versionKey] = DateTime.now().add(
                      Duration(seconds: delaySec),
                    );
                  } else {
                    _conflictNextRetryAt[versionKey] = DateTime.now().add(
                      const Duration(hours: 24),
                    );
                  }
                  failedCount++;
                  firstPushError ??= _formatError(e);
                } else if (code == 400 ||
                    code == 403 ||
                    code == 404 ||
                    code == 422) {
                  // Park non-retryable client/auth errors so the sync banner
                  // does not loop forever.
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
        if (_isStale(epoch)) return const SyncResult(skipped: true);
        // Item 50: mark each batch synced immediately so an interruption never
        // repeats work already accepted by the server.
        if (chunkSynced.isNotEmpty) {
          await _localDataSource.markAsSyncedBatch(chunkSynced);
        }
        if (authAborted) break;
      }
      if (_isStale(epoch)) return const SyncResult(skipped: true);
      pushedCount = syncedTaskVersions.length;

      if (authAborted) {
        _lastPullIncomplete = true;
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
      deletedLocallyCount = remoteTasks.where((t) => t.isDeleted).length;

      if (remoteTasks.isNotEmpty) {
        if (_isStale(epoch)) return const SyncResult(skipped: true);
        var newest = remoteTasks.first.updatedAt;
        for (final task in remoteTasks) {
          if (task.updatedAt.isAfter(newest)) newest = task.updatedAt;
        }
        await _localDataSource.setLastSyncAt(newest);
      }
      if (_isStale(epoch)) return const SyncResult(skipped: true);
      _lastPullIncomplete = false;

      if (failedCount > 0) {
        _lastErrorMessage = firstPushError ?? 'Some changes failed to sync.';
        _emitStatus(SyncStatus.error);
      } else {
        _lastErrorMessage = null;
        _emitStatus(SyncStatus.idle);
      }
      // Always notify UI when remote rows arrived or any task synced, even if
      // another task's push failed.
      if (remoteTasks.isNotEmpty || syncedTaskVersions.isNotEmpty) {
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
      if (!_isStale(epoch)) {
        _lastPullIncomplete = true;
        _lastErrorMessage = _formatError(e);
        _emitStatus(SyncStatus.error);
      }
      return SyncResult(
        pushedCount: pushedCount,
        failedCount: failedCount + 1,
        errorMessage: _isStale(epoch) ? null : _lastErrorMessage,
      );
    } finally {
      _isSyncing = false;
    }
  }

  String _formatError(Object error) {
    if (error is UnauthorizedException) {
      return 'Your session expired. Please sign in again.';
    }
    if (error is ServerException) {
      final code = error.statusCode;
      if (code == 403) {
        return 'Sync was denied by the server. Please sign in again.';
      }
      if (code == 409) {
        return 'A sync conflict occurred. Changes will stay on this device.';
      }
      if (code == 404) {
        return 'An item was missing on the server and was skipped.';
      }
      if (code == 400 || code == 422) {
        return 'Some changes could not be accepted by the server.';
      }
      return code != null
          ? 'Server unavailable (error $code). Will retry automatically.'
          : 'Could not reach the server. Will retry automatically.';
    }
    if (error is CacheException) {
      return 'Could not save changes on this device.';
    }
    // Item 23: never expose raw exception text or stack traces to users.
    return 'Sync paused due to a connection issue. Will retry automatically.';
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

  /// Pushes pending tasks and returns how many tasks remain unsynced.
  Future<({int remainingTasks, String? error})>
  pushAllAndCountRemaining() async {
    final inFlight = _activeSyncFuture;
    if (inFlight != null) {
      try {
        await inFlight;
      } catch (_) {}
    }
    final result = await syncAll();
    final remaining = (await _localDataSource.getPendingSyncTasks()).length;
    String? error = result.errorMessage;
    if (error == null && result.skipped && remaining > 0) {
      error = 'Unable to sync while offline.';
    }
    return (remainingTasks: remaining, error: error);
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
