import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/network_info.dart';
import '../../../../core/sync/companion_table_sync_service.dart';
import '../../../../core/sync/sync_service.dart';
import '../../../../core/sync/sync_summary.dart';
import 'sync_state.dart';

/// Exposes connectivity and [SyncService] status updates to the UI.
class SyncCubit extends Cubit<SyncState> {
  SyncCubit({
    required SyncService syncService,
    required NetworkInfo networkInfo,
    CompanionTableSyncService? companionSyncService,
    Future<bool> Function()? checkAuthenticated,
  }) : _syncService = syncService,
       _companionSyncService = companionSyncService,
       _networkInfo = networkInfo,
       _checkAuthenticated = checkAuthenticated,
       super(const SyncState());

  final SyncService _syncService;
  final CompanionTableSyncService? _companionSyncService;
  final NetworkInfo _networkInfo;
  final Future<bool> Function()? _checkAuthenticated;

  /// Latest persisted full sync summary across tasks and companion tables.
  Future<FullSyncSummary?> loadLastSummary() async {
    return _companionSyncService?.loadLastSummary();
  }

  static const Duration _incrementalThrottle = Duration(seconds: 15);

  StreamSubscription<bool>? _connectivitySubscription;
  StreamSubscription<SyncStatus>? _statusSubscription;
  StreamSubscription<SyncCompletionEvent>? _syncCompletedSubscription;
  Timer? _companionDebounceTimer;
  DateTime? _lastIncrementalSyncAt;

  /// Broadcasts table names whose local SQLite rows were updated by a
  /// companion pull cycle.
  Stream<Set<String>> get onCompanionTablesUpdated =>
      _companionSyncService?.onTablesUpdated ??
      const Stream<Set<String>>.empty();

  /// Checks initial connectivity, binds listeners, starts auto-sync on
  /// reconnect, and triggers an initial sync if online.
  Future<void> init() async {
    _syncService.resume();
    final isOnline = await _networkInfo.isConnected;
    final isAuth = _checkAuthenticated != null
        ? await _checkAuthenticated()
        : true;
    final lastSummary = _companionSyncService != null
        ? await _companionSyncService.loadLastSummary()
        : null;
    if (isClosed) return;

    emit(
      state.copyWith(
        isOnline: isOnline,
        isAuthenticated: isAuth,
        lastSyncedAt: lastSummary?.completedAt ?? state.lastSyncedAt,
      ),
    );

    _connectivitySubscription ??= _networkInfo.onStatusChange.listen((
      connected,
    ) {
      if (isClosed) return;
      final wasOffline = !state.isOnline;
      emit(state.copyWith(isOnline: connected));
      if (wasOffline && connected && state.isAuthenticated) {
        unawaited(syncIncremental());
      }
    });

    _statusSubscription ??= _syncService.onStatusChanged.listen((status) {
      if (isClosed) return;
      if (status == SyncStatus.error) {
        final detail = _syncService.lastErrorMessage?.trim();
        emit(
          state.copyWith(
            status: status,
            errorMessage: (detail != null && detail.isNotEmpty)
                ? detail
                : 'Sync failed. Will retry when online.',
          ),
        );
      } else if (status == SyncStatus.syncing) {
        emit(state.copyWith(status: status, clearError: true));
      } else {
        emit(state.copyWith(status: status));
      }
    });

    _syncCompletedSubscription ??= _syncService.onSyncCompleted.listen((_) {
      if (isClosed) return;
      emit(
        state.copyWith(lastSyncedAt: DateTime.now().toUtc(), clearError: true),
      );
    });

    _syncService.startListening();

    if (isOnline && isAuth) {
      unawaited(syncIncremental());
    }
  }

  /// Debounces an incremental sync for local companion table mutations
  /// (`FocusCubit`, `DailyPlanCubit`, `UnlocksCubit`).
  void scheduleCompanionSync({Duration delay = const Duration(seconds: 2)}) {
    if (isClosed) return;
    _companionDebounceTimer?.cancel();
    _companionDebounceTimer = Timer(delay, () {
      _companionDebounceTimer = null;
      if (isClosed) return;
      unawaited(syncIncremental(forceFullSync: false));
    });
  }

  /// Runs an incremental (or full) sync across tasks and companion tables.
  ///
  /// When [throttle] is `true`, calls within 15 seconds of the previous run
  /// return early to avoid hammering PostgREST on rapid focus/visibility flips.
  Future<void> syncIncremental({
    bool forceFullSync = false,
    bool throttle = false,
  }) async {
    final now = DateTime.now().toUtc();
    if (throttle &&
        _lastIncrementalSyncAt != null &&
        now.difference(_lastIncrementalSyncAt!) < _incrementalThrottle) {
      return;
    }

    if (_checkAuthenticated != null) {
      final isAuth = await _checkAuthenticated();
      if (isClosed) return;
      if (!isAuth) {
        emit(state.copyWith(isAuthenticated: false));
        return;
      }
    }

    _lastIncrementalSyncAt = DateTime.now().toUtc();

    final taskResult = await _syncService.syncAll(forceFullSync: forceFullSync);
    final companion = _companionSyncService;
    if (companion == null || isClosed) return;

    // Skip companion sync while offline so we do not fire doomed requests
    // against focus_sessions and overwrite sync.last_summary with a bogus
    // "focus blocks: offline" error.
    if (taskResult.skipped && !(await _networkInfo.isConnected)) {
      return;
    }

    final companionOutcomes = await companion.syncAll();
    if (companionOutcomes.isEmpty && taskResult.skipped) {
      return;
    }
    final completedAt = DateTime.now().toUtc();
    final summary = FullSyncSummary(
      completedAt: completedAt,
      outcomes: [
        TableSyncOutcome(
          table: 'tasks',
          label: 'tasks',
          pushed: taskResult.pushedCount,
          pulled: taskResult.pulledCount,
          error: taskResult.errorMessage,
        ),
        ...companionOutcomes,
      ],
    );
    await companion.saveSummary(summary);
    if (isClosed) return;

    String? firstCompanionError;
    for (final outcome in companionOutcomes) {
      if (outcome.hasError) {
        firstCompanionError = '${outcome.label}: ${outcome.error}';
        break;
      }
    }

    emit(
      state.copyWith(
        lastSyncedAt: completedAt,
        errorMessage: firstCompanionError,
        clearError:
            firstCompanionError == null &&
            taskResult.errorMessage == null &&
            !taskResult.skipped,
      ),
    );
  }

  /// Updates authentication state and triggers sync when online and signed in.
  Future<void> onAuthChanged(bool isAuthenticated) async {
    if (isClosed) return;
    emit(state.copyWith(isAuthenticated: isAuthenticated, clearError: true));
    if (isAuthenticated) {
      _syncService.resume();
      _syncService.startListening();
      if (state.isOnline) {
        await triggerSync();
      }
    }
  }

  /// Manually triggers a full synchronization cycle.
  Future<void> triggerSync() {
    _syncService.resetConflictRetries();
    return syncIncremental(forceFullSync: true, throttle: false);
  }

  /// Cancels active listeners and resets sync state back to defaults.
  Future<void> reset() async {
    _companionDebounceTimer?.cancel();
    _companionDebounceTimer = null;
    _lastIncrementalSyncAt = null;
    await _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    await _statusSubscription?.cancel();
    _statusSubscription = null;
    await _syncCompletedSubscription?.cancel();
    _syncCompletedSubscription = null;
    if (!isClosed) {
      emit(const SyncState());
    }
  }

  @override
  Future<void> close() async {
    _companionDebounceTimer?.cancel();
    _companionDebounceTimer = null;
    await _connectivitySubscription?.cancel();
    await _statusSubscription?.cancel();
    await _syncCompletedSubscription?.cancel();
    return super.close();
  }
}
