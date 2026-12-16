import 'package:equatable/equatable.dart';

import '../../../../core/sync/sync_service.dart';

/// Represents current network connectivity and synchronization status.
class SyncState extends Equatable {
  const SyncState({
    this.isOnline = true,
    this.status = SyncStatus.idle,
    this.lastSyncedAt,
    this.errorMessage,
  });

  final bool isOnline;
  final SyncStatus status;
  final DateTime? lastSyncedAt;
  final String? errorMessage;

  SyncState copyWith({
    bool? isOnline,
    SyncStatus? status,
    DateTime? lastSyncedAt,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SyncState(
      isOnline: isOnline ?? this.isOnline,
      status: status ?? this.status,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [isOnline, status, lastSyncedAt, errorMessage];
}
