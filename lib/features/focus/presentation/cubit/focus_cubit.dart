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
  int _selectedMinutes = 50;
  int _todayCompletedMinutes = 0;
  String? _activeTaskTitle;

  static int _clampMinutes(int minutes) => minutes.clamp(5, 180);

  /// Live total focused minutes today: completed sessions plus running elapsed.
  int get todayFocusedMinutes {
    final current = state;
    if (current is FocusRunning) {
      return _todayCompletedMinutes + _elapsedMinutesFor(current.session);
    }
    return _todayCompletedMinutes;
  }

  /// Updates the selected block length (clamped to `5..180` minutes) when idle.
  void selectDuration(int minutes) {
    final clamped = _clampMinutes(minutes);
    _selectedMinutes = clamped;
    if (state is FocusIdle && !isClosed) {
      emit(
        FocusIdle(
          selectedMinutes: _selectedMinutes,
          todayFocusedMinutes: _todayCompletedMinutes,
        ),
      );
    }
  }

  /// Refreshes today's completed focused minutes from the repository.
  Future<void> refreshTodayMinutes() async {
    final result = await _repository.getSessionsForDay(_clock.now().toLocal());
    if (result.failure != null || result.value == null) return;
    _todayCompletedMinutes = _sumCompletedMinutes(result.value!);
    if (isClosed) return;
    final current = state;
    if (current is FocusIdle) {
      emit(
        FocusIdle(
          selectedMinutes: _selectedMinutes,
          todayFocusedMinutes: _todayCompletedMinutes,
        ),
      );
    } else if (current is FocusRunning) {
      emit(
        FocusRunning(
          session: current.session,
          remainingDuration: current.remainingDuration,
          activeTaskTitle: current.activeTaskTitle,
          todayFocusedMinutes:
              _todayCompletedMinutes + _elapsedMinutesFor(current.session),
          completedMinutesToday: _todayCompletedMinutes,
        ),
      );
    } else if (current is FocusError) {
      emit(
        FocusError(
          message: current.message,
          todayFocusedMinutes: _todayCompletedMinutes,
        ),
      );
    }
  }

  /// Reconciles expired sessions and restores any currently running session.
  Future<void> load() async {
    _cancelTicker();
    final reconciled = await _repository.reconcileExpiredSessions();
    if (reconciled.failure != null) {
      if (!isClosed) {
        emit(
          FocusError(
            message: reconciled.failure!.message,
            todayFocusedMinutes: _todayCompletedMinutes,
          ),
        );
      }
      return;
    }

    await _loadTodayCompletedMinutes();

    final running = await _repository.getRunningSession();
    if (running.failure != null) {
      if (!isClosed) {
        emit(
          FocusError(
            message: running.failure!.message,
            todayFocusedMinutes: _todayCompletedMinutes,
          ),
        );
      }
      return;
    }

    final session = running.value;
    if (session == null) {
      _activeTaskTitle = null;
      if (!isClosed) {
        emit(
          FocusIdle(
            selectedMinutes: _selectedMinutes,
            todayFocusedMinutes: _todayCompletedMinutes,
          ),
        );
      }
      return;
    }

    _enterRunning(session);
  }

  /// Starts a new focus or contest block after reconciling expired sessions.
  ///
  /// If a session is already running, this is a non-destructive no-op so the
  /// active session is never overwritten.
  Future<void> startBlock({
    String? taskId,
    String? taskTitle,
    int? plannedMinutes,
    String kind = FocusSession.kindFocus,
  }) async {
    if (state is FocusRunning) return;

    final duration = _clampMinutes(plannedMinutes ?? _selectedMinutes);
    _cancelTicker();
    final reconciled = await _repository.reconcileExpiredSessions();
    if (reconciled.failure != null) {
      if (!isClosed) {
        emit(
          FocusError(
            message: reconciled.failure!.message,
            todayFocusedMinutes: _todayCompletedMinutes,
          ),
        );
      }
      return;
    }

    final started = await _repository.startSession(
      taskId: taskId,
      plannedMinutes: duration,
      kind: kind,
    );
    if (started.failure != null || started.value == null) {
      if (!isClosed) {
        emit(
          FocusError(
            message: started.failure?.message ?? 'Unable to start focus block.',
            todayFocusedMinutes: _todayCompletedMinutes,
          ),
        );
      }
      return;
    }

    _selectedMinutes = duration;
    _activeTaskTitle = taskTitle;
    await _loadTodayCompletedMinutes();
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
      if (!isClosed) {
        emit(
          FocusError(
            message: result.failure!.message,
            todayFocusedMinutes: _todayCompletedMinutes,
          ),
        );
      }
      return;
    }

    _activeTaskTitle = null;
    await _loadTodayCompletedMinutes();
    if (!isClosed) {
      emit(
        FocusIdle(
          selectedMinutes: _selectedMinutes,
          todayFocusedMinutes: _todayCompletedMinutes,
        ),
      );
    }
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
      if (!isClosed) {
        emit(
          FocusError(
            message: result.failure!.message,
            todayFocusedMinutes: _todayCompletedMinutes,
          ),
        );
      }
      return;
    }

    _activeTaskTitle = null;
    await _loadTodayCompletedMinutes();
    if (!isClosed) {
      emit(
        FocusIdle(
          selectedMinutes: _selectedMinutes,
          todayFocusedMinutes: _todayCompletedMinutes,
        ),
      );
    }
  }

  Future<void> _loadTodayCompletedMinutes() async {
    final result = await _repository.getSessionsForDay(_clock.now().toLocal());
    if (result.failure != null || result.value == null) return;
    _todayCompletedMinutes = _sumCompletedMinutes(result.value!);
  }

  static int _sumCompletedMinutes(List<FocusSession> sessions) {
    var total = 0;
    for (final session in sessions) {
      if (!session.isDeleted &&
          session.endedAt != null &&
          session.actualMinutes > 0) {
        total += session.actualMinutes;
      }
    }
    return total;
  }

  void _enterRunning(FocusSession session) {
    final remaining = _remainingFor(session);
    if (remaining <= Duration.zero) {
      unawaited(_completeExpired());
      return;
    }

    if (!isClosed) {
      emit(
        FocusRunning(
          session: session,
          remainingDuration: remaining,
          activeTaskTitle: _activeTaskTitle,
          todayFocusedMinutes:
              _todayCompletedMinutes + _elapsedMinutesFor(session),
          completedMinutesToday: _todayCompletedMinutes,
        ),
      );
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

    emit(
      FocusRunning(
        session: session,
        remainingDuration: remaining,
        activeTaskTitle: _activeTaskTitle,
        todayFocusedMinutes:
            _todayCompletedMinutes + _elapsedMinutesFor(session),
        completedMinutesToday: _todayCompletedMinutes,
      ),
    );
  }

  Future<void> _completeExpired() async {
    final result = await _repository.reconcileExpiredSessions();
    if (isClosed) return;
    if (result.failure != null) {
      emit(
        FocusError(
          message: result.failure!.message,
          todayFocusedMinutes: _todayCompletedMinutes,
        ),
      );
      return;
    }
    _activeTaskTitle = null;
    await _loadTodayCompletedMinutes();
    if (isClosed) return;
    emit(
      FocusIdle(
        selectedMinutes: _selectedMinutes,
        todayFocusedMinutes: _todayCompletedMinutes,
      ),
    );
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
