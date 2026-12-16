import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/network_info.dart';
import '../../../../core/sync/sync_service.dart';
import 'sync_state.dart';

/// Exposes connectivity and [SyncService] status updates to the UI.
class SyncCubit extends Cubit<SyncState> {
  SyncCubit({
    required SyncService syncService,
    required NetworkInfo networkInfo,
  })  : _syncService = syncService,
        _networkInfo = networkInfo,
        super(const SyncState());

  final SyncService _syncService;
  final NetworkInfo _networkInfo;

  StreamSubscription<bool>? _connectivitySubscription;
  StreamSubscription<SyncStatus>? _statusSubscription;
  StreamSubscription<void>? _syncCompletedSubscription;

  /// Checks initial connectivity, binds listeners, starts auto-sync on
  /// reconnect, and triggers an initial sync if online.
  Future<void> init() async {
    final isOnline = await _networkInfo.isConnected;
    if (isClosed) return;

    emit(state.copyWith(isOnline: isOnline));

    _connectivitySubscription ??= _networkInfo.onStatusChange.listen(
      (connected) {
        if (isClosed) return;
        emit(state.copyWith(isOnline: connected));
      },
    );

    _statusSubscription ??= _syncService.onStatusChanged.listen(
      (status) {
        if (isClosed) return;
        if (status == SyncStatus.error) {
          emit(
            state.copyWith(
              status: status,
              errorMessage: 'Sync failed. Will retry when online.',
            ),
          );
        } else if (status == SyncStatus.syncing) {
          emit(state.copyWith(status: status, clearError: true));
        } else {
          emit(state.copyWith(status: status));
        }
      },
    );

    _syncCompletedSubscription ??= _syncService.onSyncCompleted.listen((_) {
      if (isClosed) return;
      emit(
        state.copyWith(
          lastSyncedAt: DateTime.now().toUtc(),
          clearError: true,
        ),
      );
    });

    _syncService.startListening();

    if (isOnline) {
      unawaited(_syncService.syncAll());
    }
  }

  /// Manually triggers a full synchronization cycle.
  Future<void> triggerSync() async {
    await _syncService.syncAll();
  }

  @override
  Future<void> close() async {
    await _connectivitySubscription?.cancel();
    await _statusSubscription?.cancel();
    await _syncCompletedSubscription?.cancel();
    return super.close();
  }
}
