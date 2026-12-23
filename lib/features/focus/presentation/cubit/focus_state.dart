import 'package:equatable/equatable.dart';

import '../../domain/entities/focus_session.dart';

/// Sealed UI state for [FocusCubit].
sealed class FocusState extends Equatable {
  const FocusState();

  @override
  List<Object?> get props => const [];
}

/// No focus session is currently running.
final class FocusIdle extends FocusState {
  const FocusIdle();
}

/// A focus or contest session is actively counting down.
final class FocusRunning extends FocusState {
  const FocusRunning({
    required this.session,
    required this.remainingDuration,
  });

  final FocusSession session;
  final Duration remainingDuration;

  @override
  List<Object?> get props => [session, remainingDuration];
}

/// An error occurred while starting, reconciling, or ending a session.
final class FocusError extends FocusState {
  const FocusError({required this.message});

  final String message;

  @override
  List<Object?> get props => [message];
}
