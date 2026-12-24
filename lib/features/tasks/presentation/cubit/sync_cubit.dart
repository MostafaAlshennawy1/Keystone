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

  StreamSubscription<bool>? _connectivitySubscription;
  StreamSubscription<SyncStatus>? _statusSubscription;
  StreamSubscription<SyncCompletionEvent>? _syncCompletedSubscription;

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
      emit(state.copyWith(isOnline: connected));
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
      unawaited(_syncService.syncAll());
    }
  }

  /// Updates authentication state and triggers sync when online and signed in.
  Future<void> onAuthChanged(bool isAuthenticated) async {
    if (isClosed) return;
    emit(state.copyWith(isAuthenticated: isAuthenticated, clearError: true));
    if (isAuthenticated && state.isOnline) {
      await triggerSync();
    }
  }

  /// Manually triggers a full synchronization cycle.
  Future<void> triggerSync() async {
    if (_checkAuthenticated != null) {
      final isAuth = await _checkAuthenticated();
      if (isClosed) return;
      if (!isAuth) {
        emit(state.copyWith(isAuthenticated: false));
        return;
      }
    }
    // Manual syncs pull a full snapshot so remotely deleted tasks reconcile.
    final taskResult = await _syncService.syncAll(forceFullSync: true);
    final companion = _companionSyncService;
    if (companion != null && !taskResult.skipped) {
      final companionOutcomes = await companion.syncAll();
      final summary = FullSyncSummary(
        completedAt: DateTime.now().toUtc(),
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
    }
  }

  /// Cancels active listeners and resets sync state back to defaults.
  Future<void> reset() async {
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
    await _connectivitySubscription?.cancel();
    await _statusSubscription?.cancel();
    await _syncCompletedSubscription?.cancel();
    return super.close();
  }
}
