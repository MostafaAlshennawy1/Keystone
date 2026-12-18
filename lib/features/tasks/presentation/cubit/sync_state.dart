import 'package:equatable/equatable.dart';

import '../../../../core/sync/sync_service.dart';

/// Represents current network connectivity and synchronization status.
class SyncState extends Equatable {
  const SyncState({
    this.isOnline = true,
    this.isAuthenticated = true,
    this.status = SyncStatus.idle,
    this.lastSyncedAt,
    this.errorMessage,
  });

  final bool isOnline;
  final bool isAuthenticated;
  final SyncStatus status;
  final DateTime? lastSyncedAt;
  final String? errorMessage;

  SyncState copyWith({
    bool? isOnline,
    bool? isAuthenticated,
    SyncStatus? status,
    DateTime? lastSyncedAt,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SyncState(
      isOnline: isOnline ?? this.isOnline,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      status: status ?? this.status,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        isOnline,
        isAuthenticated,
        status,
        lastSyncedAt,
        errorMessage,
      ];
}
