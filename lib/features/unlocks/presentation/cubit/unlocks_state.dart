import 'package:equatable/equatable.dart';

import '../../../progress/domain/progress_rules.dart';

/// State hierarchy for [UnlocksCubit].
sealed class UnlocksState extends Equatable {
  const UnlocksState();

  @override
  List<Object?> get props => const [];
}

/// Initial state before the first [UnlocksCubit.load] call.
class UnlocksInitial extends UnlocksState {
  const UnlocksInitial();
}

/// Transient loading state while rebuilding progress stats and reading unlocks.
class UnlocksLoading extends UnlocksState {
  const UnlocksLoading();
}

/// Loaded state containing live progress summary, point balances, and unlock sets.
class UnlocksLoaded extends UnlocksState {
  const UnlocksLoaded({
    required this.summary,
    required this.lifetimePoints,
    required this.spentPoints,
    required this.availablePoints,
    required this.activeUnlockIds,
    required this.permanentlyOwnedIds,
    required this.rentalExpiries,
    this.feedbackMessage,
  });

  final ProgressSummary summary;
  final int lifetimePoints;
  final int spentPoints;
  final int availablePoints;

  /// All active unlock IDs, including rating-earned tier unlocks, permanently
  /// owned unlocks, active rentals, and normalized theme IDs.
  final Set<String> activeUnlockIds;

  /// Record IDs where `expiresAt == null`.
  final Set<String> permanentlyOwnedIds;

  /// Active (unexpired) timed rental IDs mapped to their UTC expiry timestamp.
  final Map<String, DateTime> rentalExpiries;

  /// Optional transient status or error feedback from the latest action.
  final String? feedbackMessage;

  UnlocksLoaded copyWith({
    ProgressSummary? summary,
    int? lifetimePoints,
    int? spentPoints,
    int? availablePoints,
    Set<String>? activeUnlockIds,
    Set<String>? permanentlyOwnedIds,
    Map<String, DateTime>? rentalExpiries,
    String? feedbackMessage,
    bool clearFeedback = false,
  }) {
    return UnlocksLoaded(
      summary: summary ?? this.summary,
      lifetimePoints: lifetimePoints ?? this.lifetimePoints,
      spentPoints: spentPoints ?? this.spentPoints,
      availablePoints: availablePoints ?? this.availablePoints,
      activeUnlockIds: activeUnlockIds ?? this.activeUnlockIds,
      permanentlyOwnedIds: permanentlyOwnedIds ?? this.permanentlyOwnedIds,
      rentalExpiries: rentalExpiries ?? this.rentalExpiries,
      feedbackMessage:
          clearFeedback ? null : (feedbackMessage ?? this.feedbackMessage),
    );
  }

  @override
  List<Object?> get props => [
    summary,
    lifetimePoints,
    spentPoints,
    availablePoints,
    activeUnlockIds,
    permanentlyOwnedIds,
    rentalExpiries,
    feedbackMessage,
  ];
}

/// Error state emitted when loading unlock data fails.
class UnlocksError extends UnlocksState {
  const UnlocksError(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}
