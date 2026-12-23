import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/time/clock.dart';
import '../../domain/entities/focus_session.dart';
import '../../domain/repositories/focus_repository.dart';
import 'focus_state.dart';

/// Manages the active focus block lifecycle and countdown ticker.
class FocusCubit extends Cubit<FocusState> {
  FocusCubit({
    required FocusRepository repository,
    required Clock clock,
  }) : _repository = repository,
       _clock = clock,
       super(const FocusIdle());

  final FocusRepository _repository;
  final Clock _clock;

  Timer? _ticker;

  /// Reconciles expired sessions and restores any currently running session.
  Future<void> load() async {
    _cancelTicker();
    final reconciled = await _repository.reconcileExpiredSessions();
    if (reconciled.failure != null) {
      if (!isClosed) emit(FocusError(message: reconciled.failure!.message));
      return;
    }

    final running = await _repository.getRunningSession();
    if (running.failure != null) {
      if (!isClosed) emit(FocusError(message: running.failure!.message));
      return;
    }

    final session = running.value;
    if (session == null) {
      if (!isClosed) emit(const FocusIdle());
      return;
    }

    _enterRunning(session);
  }

  /// Starts a new focus or contest block after reconciling expired sessions.
  Future<void> startBlock({
    String? taskId,
    int plannedMinutes = 50,
    String kind = FocusSession.kindFocus,
  }) async {
    _cancelTicker();
    final reconciled = await _repository.reconcileExpiredSessions();
    if (reconciled.failure != null) {
      if (!isClosed) emit(FocusError(message: reconciled.failure!.message));
      return;
    }

    final started = await _repository.startSession(
      taskId: taskId,
      plannedMinutes: plannedMinutes,
      kind: kind,
    );
    if (started.failure != null || started.value == null) {
      if (!isClosed) {
        emit(
          FocusError(
            message: started.failure?.message ?? 'Unable to start focus block.',
          ),
        );
      }
      return;
    }

    _enterRunning(started.value!);
  }

  /// Completes the currently running block with elapsed minutes.
  Future<void> finishBlock() async {
    final current = state;
    if (current is! FocusRunning) return;

    _cancelTicker();
    final elapsedMinutes = _elapsedMinutesFor(current.session);
    final result = await _repository.finishSession(
      current.session.id,
      actualMinutes: elapsedMinutes,
    );
    if (result.failure != null) {
      if (!isClosed) emit(FocusError(message: result.failure!.message));
      return;
    }

    if (!isClosed) emit(const FocusIdle());
  }

  /// Abandons the currently running block early, recording elapsed minutes.
  Future<void> abandonBlock() async {
    final current = state;
    if (current is! FocusRunning) return;

    _cancelTicker();
    final elapsedMinutes = _elapsedMinutesFor(current.session);
    final result = await _repository.abandonSession(
      current.session.id,
      actualMinutes: elapsedMinutes,
    );
    if (result.failure != null) {
      if (!isClosed) emit(FocusError(message: result.failure!.message));
      return;
    }

    if (!isClosed) emit(const FocusIdle());
  }

  void _enterRunning(FocusSession session) {
    final remaining = _remainingFor(session);
    if (remaining <= Duration.zero) {
      unawaited(_completeExpired());
      return;
    }

    if (!isClosed) {
      emit(FocusRunning(session: session, remainingDuration: remaining));
    }

    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _onTick(session),
    );
  }

  void _onTick(FocusSession session) {
    if (isClosed) {
      _cancelTicker();
      return;
    }

    final remaining = _remainingFor(session);
    if (remaining <= Duration.zero) {
      _cancelTicker();
      unawaited(_completeExpired());
      return;
    }

    emit(FocusRunning(session: session, remainingDuration: remaining));
  }

  Future<void> _completeExpired() async {
    final result = await _repository.reconcileExpiredSessions();
    if (isClosed) return;
    if (result.failure != null) {
      emit(FocusError(message: result.failure!.message));
      return;
    }
    emit(const FocusIdle());
  }

  Duration _remainingFor(FocusSession session) {
    final remaining = session.plannedEndAt.difference(_clock.now().toUtc());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  int _elapsedMinutesFor(FocusSession session) {
    final elapsed = _clock
        .now()
        .toUtc()
        .difference(session.startedAt.toUtc())
        .inMinutes;
    if (elapsed < 0) return 0;
    if (elapsed > session.plannedMinutes) return session.plannedMinutes;
    return elapsed;
  }

  void _cancelTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  Future<void> close() {
    _cancelTicker();
    return super.close();
  }
}
