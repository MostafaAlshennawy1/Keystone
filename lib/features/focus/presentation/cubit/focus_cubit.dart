import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/database/local_database.dart';
import '../../../../core/time/clock.dart';
import '../../domain/entities/focus_session.dart';
import '../../domain/repositories/focus_repository.dart';
import 'focus_state.dart';

/// Manages the active focus block lifecycle and countdown ticker.
class FocusCubit extends Cubit<FocusState> {
  FocusCubit({
    required FocusRepository repository,
    required Clock clock,
    LocalDatabase? localDatabase,
    void Function()? onLocalMutation,
  }) : _repository = repository,
       _clock = clock,
       _localDatabase = localDatabase,
       _onLocalMutation = onLocalMutation,
       super(const FocusIdle());

  static const String lastMinutesSettingKey = 'focus.last_minutes';

  final FocusRepository _repository;
  final Clock _clock;
  LocalDatabase? _localDatabase;
  void Function()? _onLocalMutation;

  /// Sets or clears the callback invoked after local focus persistence mutations.
  void setOnLocalMutation(void Function()? cb) {
    _onLocalMutation = cb;
  }

  /// Attaches a [LocalDatabase] instance for persisting the last selected
  /// focus duration when it is not provided via the constructor.
  void attachDatabase(LocalDatabase localDatabase) {
    _localDatabase = localDatabase;
  }

  Timer? _ticker;
  int _selectedMinutes = 50;
  int _todayCompletedMinutes = 0;
  String? _activeTaskTitle;
  Duration _pausedOffset = Duration.zero;
  DateTime? _pausedAt;
  DateTime? _breakEndAt;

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
    unawaited(_persistSelectedMinutes(clamped));
    if (state is FocusIdle && !isClosed) {
      emit(
        FocusIdle(
          selectedMinutes: _selectedMinutes,
          todayFocusedMinutes: _todayCompletedMinutes,
        ),
      );
    }
  }

  Future<void> _persistSelectedMinutes(int minutes) async {
    final db = _localDatabase;
    if (db == null) return;
    try {
      await db.setSetting(lastMinutesSettingKey, minutes.toString());
    } catch (_) {
      // Safe no-op if persistence is unavailable.
    }
  }

  Future<void> _restoreSelectedMinutes() async {
    final db = _localDatabase;
    if (db == null) return;
    try {
      final raw = await db.getSetting(lastMinutesSettingKey);
      if (raw == null) return;
      final parsed = int.tryParse(raw.trim());
      if (parsed != null) {
        _selectedMinutes = _clampMinutes(parsed);
      }
    } catch (_) {
      // Fall back to default/current selection if reading fails.
    }
  }

  /// Refreshes today's completed focused minutes from the repository.
  Future<void> refreshTodayMinutes() async {
    final loaded = await _loadTodayCompletedMinutes();
    if (!loaded || isClosed) return;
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
          isPaused: current.isPaused,
          pausedRemaining: current.pausedRemaining,
        ),
      );
    } else if (current is FocusBreak) {
      emit(
        FocusBreak(
          plannedMinutes: current.plannedMinutes,
          remainingDuration: current.remainingDuration,
          isPaused: current.isPaused,
          todayFocusedMinutes: _todayCompletedMinutes,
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
    _resetPauseTracking();
    _breakEndAt = null;
    await _restoreSelectedMinutes();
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
    _resetPauseTracking();
    _breakEndAt = null;
    await _loadTodayCompletedMinutes();
    _enterRunning(started.value!);
    _onLocalMutation?.call();
  }

  /// Pauses the active focus block countdown and freezes remaining duration.
  void pauseBlock() {
    final current = state;
    if (current is! FocusRunning || current.isPaused) return;

    _cancelTicker();
    final remaining = _remainingFor(current.session);
    _pausedAt = _clock.now().toUtc();
    if (!isClosed) {
      emit(
        FocusRunning(
          session: current.session,
          remainingDuration: remaining,
          activeTaskTitle: current.activeTaskTitle,
          todayFocusedMinutes:
              _todayCompletedMinutes + _elapsedMinutesFor(current.session),
          completedMinutesToday: _todayCompletedMinutes,
          isPaused: true,
          pausedRemaining: remaining,
        ),
      );
    }
  }

  /// Resumes a paused focus block, preserving total paused wall-clock time.
  void resumeBlock() {
    final current = state;
    if (current is! FocusRunning || !current.isPaused) return;

    if (_pausedAt != null) {
      final pausedDelta = _clock.now().toUtc().difference(_pausedAt!);
      if (!pausedDelta.isNegative) {
        _pausedOffset += pausedDelta;
      }
      _pausedAt = null;
    }

    final remaining = _remainingFor(current.session);
    if (remaining <= Duration.zero) {
      unawaited(_completeExpired());
      return;
    }

    if (!isClosed) {
      emit(
        FocusRunning(
          session: current.session,
          remainingDuration: remaining,
          activeTaskTitle: current.activeTaskTitle,
          todayFocusedMinutes:
              _todayCompletedMinutes + _elapsedMinutesFor(current.session),
          completedMinutesToday: _todayCompletedMinutes,
          isPaused: false,
          pausedRemaining: null,
        ),
      );
    }

    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _onTick(current.session),
    );
  }

  /// Starts a lightweight in-memory short break without persisting a
  /// `focus_sessions` row or affecting daily focus totals.
  void startBreak({int minutes = 5}) {
    if (state is FocusRunning) return;

    _cancelTicker();
    _resetPauseTracking();
    final duration = minutes.clamp(1, 60);
    final totalDuration = Duration(minutes: duration);
    _breakEndAt = _clock.now().toUtc().add(totalDuration);
    _activeTaskTitle = null;

    if (!isClosed) {
      emit(
        FocusBreak(
          plannedMinutes: duration,
          remainingDuration: totalDuration,
          todayFocusedMinutes: _todayCompletedMinutes,
        ),
      );
    }

    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _onBreakTick(duration),
    );
  }

  /// Ends the active short break and returns to [FocusIdle].
  void endBreak() {
    if (state is! FocusBreak) return;
    _cancelTicker();
    _breakEndAt = null;
    if (!isClosed) {
      emit(
        FocusIdle(
          selectedMinutes: _selectedMinutes,
          todayFocusedMinutes: _todayCompletedMinutes,
        ),
      );
    }
  }

  /// Reconciles local UI state after a remote sync updates `focus_sessions`.
  ///
  /// Enables seamless cross-device continuation:
  /// - If this device is idle and another device started a running session,
  ///   this device picks up the live countdown at its exact remaining time.
  /// - If this device is running a session that was finished/abandoned on
  ///   another device, this device transitions cleanly back to idle.
  Future<void> syncActiveSessionFromRepository() async {
    await _repository.reconcileExpiredSessions();
    await _loadTodayCompletedMinutes();
    final running = await _repository.getRunningSession();
    if (isClosed || running.failure != null) return;

    final remoteSession = running.value;
    final current = state;

    if (current is FocusIdle && remoteSession != null) {
      _resetPauseTracking();
      _breakEndAt = null;
      _enterRunning(remoteSession);
      return;
    }

    if (current is FocusRunning) {
      if (remoteSession == null) {
        _cancelTicker();
        _activeTaskTitle = null;
        _resetPauseTracking();
        emit(
          FocusIdle(
            selectedMinutes: _selectedMinutes,
            todayFocusedMinutes: _todayCompletedMinutes,
          ),
        );
        return;
      }
      if (remoteSession.id != current.session.id) {
        _cancelTicker();
        _resetPauseTracking();
        _enterRunning(remoteSession);
        return;
      }
    }

    await refreshTodayMinutes();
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
    _resetPauseTracking();
    await _loadTodayCompletedMinutes();
    if (!isClosed) {
      emit(
        FocusIdle(
          selectedMinutes: _selectedMinutes,
          todayFocusedMinutes: _todayCompletedMinutes,
        ),
      );
    }
    _onLocalMutation?.call();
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
    _resetPauseTracking();
    await _loadTodayCompletedMinutes();
    if (!isClosed) {
      emit(
        FocusIdle(
          selectedMinutes: _selectedMinutes,
          todayFocusedMinutes: _todayCompletedMinutes,
        ),
      );
    }
    _onLocalMutation?.call();
  }

  Future<bool> _loadTodayCompletedMinutes() async {
    final nowLocal = _clock.now().toLocal();
    final localMidnight = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
    final nextLocalMidnight = DateTime(
      nowLocal.year,
      nowLocal.month,
      nowLocal.day + 1,
    );
    final startUtc = localMidnight.toUtc();
    final endUtc = nextLocalMidnight.toUtc();

    final result = await _repository.getSessionsForDay(localMidnight);
    if (result.failure != null || result.value == null) return false;
    _todayCompletedMinutes = _sumCompletedMinutes(
      result.value!,
      startUtc: startUtc,
      endUtc: endUtc,
    );
    return true;
  }

  static int _sumCompletedMinutes(
    List<FocusSession> sessions, {
    required DateTime startUtc,
    required DateTime endUtc,
  }) {
    var total = 0;
    for (final session in sessions) {
      if (!session.isDeleted &&
          session.endedAt != null &&
          session.actualMinutes > 0) {
        final startedUtc = session.startedAt.toUtc();
        if (!startedUtc.isBefore(startUtc) && startedUtc.isBefore(endUtc)) {
          total += session.actualMinutes;
        }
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

  void _onBreakTick(int plannedMinutes) {
    if (isClosed) {
      _cancelTicker();
      return;
    }

    final endAt = _breakEndAt;
    if (endAt == null) {
      _cancelTicker();
      return;
    }

    final remaining = endAt.difference(_clock.now().toUtc());
    if (remaining <= Duration.zero) {
      endBreak();
      return;
    }

    emit(
      FocusBreak(
        plannedMinutes: plannedMinutes,
        remainingDuration: remaining,
        todayFocusedMinutes: _todayCompletedMinutes,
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
    _resetPauseTracking();
    await _loadTodayCompletedMinutes();
    if (isClosed) return;
    emit(
      FocusIdle(
        selectedMinutes: _selectedMinutes,
        todayFocusedMinutes: _todayCompletedMinutes,
      ),
    );
    if (result.value != null && result.value!.isNotEmpty) {
      _onLocalMutation?.call();
    }
  }

  Duration _remainingFor(FocusSession session) {
    final effectiveEnd = session.plannedEndAt.add(_pausedOffset);
    final remaining = effectiveEnd.difference(_clock.now().toUtc());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  int _elapsedMinutesFor(FocusSession session) {
    final now = _clock.now().toUtc();
    final activePause = _pausedAt != null ? now.difference(_pausedAt!) : Duration.zero;
    final totalPaused = _pausedOffset + (activePause.isNegative ? Duration.zero : activePause);
    final elapsed = (now.difference(session.startedAt.toUtc()) - totalPaused).inMinutes;
    if (elapsed < 0) return 0;
    if (elapsed > session.plannedMinutes) return session.plannedMinutes;
    return elapsed;
  }

  void _resetPauseTracking() {
    _pausedOffset = Duration.zero;
    _pausedAt = null;
  }

  /// Cancels any active ticker and returns to [FocusIdle].
  void reset() {
    _cancelTicker();
    _resetPauseTracking();
    _breakEndAt = null;
    _activeTaskTitle = null;
    _todayCompletedMinutes = 0;
    if (!isClosed) {
      emit(FocusIdle(selectedMinutes: _selectedMinutes));
    }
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
