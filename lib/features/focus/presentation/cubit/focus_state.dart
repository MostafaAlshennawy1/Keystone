import 'package:equatable/equatable.dart';

import '../../domain/entities/focus_session.dart';

/// Sealed UI state for [FocusCubit].
sealed class FocusState extends Equatable {
  const FocusState({this.todayFocusedMinutes = 0});

  /// Total focused minutes today (completed sessions plus any live elapsed).
  final int todayFocusedMinutes;

  /// Total focused seconds today without double-counting completed sessions.
  int get todayFocusedSeconds => todayFocusedMinutes * 60;

  @override
  List<Object?> get props => [todayFocusedMinutes];
}

/// No focus session is currently running.
final class FocusIdle extends FocusState {
  const FocusIdle({
    this.selectedMinutes = 50,
    super.todayFocusedMinutes,
  });

  final int selectedMinutes;

  @override
  List<Object?> get props => [selectedMinutes, todayFocusedMinutes];
}

/// A focus or contest session is actively counting down (or paused).
final class FocusRunning extends FocusState {
  const FocusRunning({
    required this.session,
    required this.remainingDuration,
    this.activeTaskTitle,
    super.todayFocusedMinutes,
    this.completedMinutesToday = 0,
    this.isPaused = false,
    this.pausedRemaining,
  });

  final FocusSession session;
  final Duration remainingDuration;
  final String? activeTaskTitle;

  /// Completed minutes from finished/abandoned sessions today (excluding this
  /// active session) so [todayFocusedSeconds] never double-counts.
  final int completedMinutesToday;

  /// Whether the active countdown ticker is paused.
  final bool isPaused;

  /// Frozen remaining duration captured when the block was paused.
  final Duration? pausedRemaining;

  int get elapsedSeconds {
    final totalSeconds = session.plannedMinutes * 60;
    final effectiveRemaining = isPaused && pausedRemaining != null
        ? pausedRemaining!
        : remainingDuration;
    final remainingSeconds = effectiveRemaining.isNegative
        ? 0
        : effectiveRemaining.inSeconds;
    return (totalSeconds - remainingSeconds).clamp(0, totalSeconds);
  }

  @override
  int get todayFocusedSeconds => (completedMinutesToday * 60) + elapsedSeconds;

  @override
  List<Object?> get props => [
    session,
    remainingDuration,
    activeTaskTitle,
    todayFocusedMinutes,
    completedMinutesToday,
    isPaused,
    pausedRemaining,
  ];
}

/// A lightweight in-memory short break countdown that never writes a
/// `focus_sessions` row or inflates focus totals.
final class FocusBreak extends FocusState {
  const FocusBreak({
    required this.plannedMinutes,
    required this.remainingDuration,
    this.isPaused = false,
    super.todayFocusedMinutes,
  });

  final int plannedMinutes;
  final Duration remainingDuration;
  final bool isPaused;

  @override
  List<Object?> get props => [
    plannedMinutes,
    remainingDuration,
    isPaused,
    todayFocusedMinutes,
  ];
}

/// An error occurred while starting, reconciling, or ending a session.
final class FocusError extends FocusState {
  const FocusError({
    required this.message,
    super.todayFocusedMinutes,
  });

  final String message;

  @override
  List<Object?> get props => [message, todayFocusedMinutes];
}
