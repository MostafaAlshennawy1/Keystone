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
  void Function()? _onPauseOrEndSound;
  void Function(FocusSession ended)? _onSessionEnded;

  /// Sets an optional hook invoked on pause/finish/abandon to auto-stop ambient sound.
  void setOnPauseOrEndSound(void Function()? cb) {
    _onPauseOrEndSound = cb;
  }

  /// Sets an optional hook invoked after a session is finalized (e.g. reflection sheet).
  void setOnSessionEnded(void Function(FocusSession ended)? cb) {
    _onSessionEnded = cb;
  }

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
  DateTime? _breakEndAt;
  int _lastCheckpointMinute = 0;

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
  bool _isStarting = false;
  bool _isEnding = false;

  Future<void> startBlock({
    String? taskId,
    String? taskTitle,
    int? plannedMinutes,
    String kind = FocusSession.kindFocus,
  }) async {
    if (state is FocusRunning || _isStarting) return;
    _isStarting = true;
    try {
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
              message:
                  started.failure?.message ?? 'Unable to start focus block.',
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
    } finally {
      _isStarting = false;
    }
    // Running sessions stay local to this device until finished/abandoned
    // so simultaneous timers across devices never conflict.
  }

  /// Pauses the active focus block countdown and persists paused_at to SQLite.
  Future<void> pauseBlock() async {
    final current = state;
    if (current is! FocusRunning || current.isPaused) return;

    _cancelTicker();
    final res = await _repository.pauseSession(current.session.id);
    if (isClosed) return;
    if (res.failure != null || res.value == null) {
      // Do not fake paused state in memory when persistence fails; only
      // restart ticker if the session is still running.
      if (state is FocusRunning && !isClosed) {
        _ticker = Timer.periodic(
          const Duration(seconds: 1),
          (_) => _onTick(current.session),
        );
      }
      return;
    }
    final pausedSession = res.value!;
    final remaining = _remainingFor(pausedSession);

    emit(
      FocusRunning(
        session: pausedSession,
        remainingDuration: remaining,
        activeTaskTitle: current.activeTaskTitle,
        todayFocusedMinutes:
            _todayCompletedMinutes + _elapsedMinutesFor(pausedSession),
        completedMinutesToday: _todayCompletedMinutes,
        isPaused: true,
        pausedRemaining: remaining,
      ),
    );
    _onPauseOrEndSound?.call();
  }

  /// Resumes a paused focus block and persists accumulated paused_seconds.
  Future<void> resumeBlock() async {
    final current = state;
    if (current is! FocusRunning || !current.isPaused) return;

    _cancelTicker();
    final res = await _repository.resumeSession(current.session.id);
    if (isClosed) return;
    if (res.failure != null || res.value == null) {
      return;
    }
    final resumedSession = res.value!;

    final remaining = _remainingFor(resumedSession);
    emit(
      FocusRunning(
        session: resumedSession,
        remainingDuration: remaining,
        activeTaskTitle: current.activeTaskTitle,
        todayFocusedMinutes:
            _todayCompletedMinutes + _elapsedMinutesFor(resumedSession),
        completedMinutesToday: _todayCompletedMinutes,
        isPaused: false,
        pausedRemaining: null,
      ),
    );
    if (remaining <= Duration.zero) {
      unawaited(finishBlock());
      return;
    }

    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _onTick(resumedSession),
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

  /// Refreshes today's completed focus minutes after a remote sync updates
  /// `focus_sessions`. Running timers remain strictly local per device so
  /// simultaneous timers on mobile and web never conflict or cancel each other.
  Future<void> syncActiveSessionFromRepository() async {
    await _repository.reconcileExpiredSessions();
    await refreshTodayMinutes();
  }

  /// Completes the currently running block with elapsed minutes.
  Future<void> finishBlock() async {
    final current = state;
    if (current is! FocusRunning || _isEnding) return;
    _isEnding = true;
    try {
      _cancelTicker();
      final elapsedMinutes = _elapsedMinutesFor(current.session);
      // Item 10: a block is completed only at >= 80% of its planned length.
      final meetsThreshold = current.session.meetsCompletionThreshold(
        elapsedMinutes,
      );
      final result = meetsThreshold
          ? await _repository.finishSession(
              current.session.id,
              actualMinutes: elapsedMinutes,
            )
          : await _repository.abandonSession(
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
      _onPauseOrEndSound?.call();
      if (result.value != null && result.value!.actualMinutes >= 1) {
        _onSessionEnded?.call(result.value!);
      }
    } finally {
      _isEnding = false;
    }
  }

  /// Immediately checkpoints the active running session's elapsed focused
  /// minutes without modifying `is_synced` (safe on lifecycle pause/background).
  Future<void> checkpointNow() async {
    final current = state;
    if (current is! FocusRunning || current.isPaused) return;
    final elapsed = _elapsedMinutesFor(current.session).clamp(
      0,
      current.session.plannedMinutes,
    );
    if (elapsed > _lastCheckpointMinute) {
      _lastCheckpointMinute = elapsed;
    }
    await _repository.checkpointRunningSession(
      current.session.id,
      actualMinutes: elapsed,
    );
  }

  /// Abandons the currently running block early, recording elapsed minutes.
  Future<void> abandonBlock() async {
    final current = state;
    if (current is! FocusRunning || _isEnding) return;
    _isEnding = true;
    try {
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
      _onPauseOrEndSound?.call();
      if (result.value != null && result.value!.actualMinutes >= 1) {
        _onSessionEnded?.call(result.value!);
      }
    } finally {
      _isEnding = false;
    }
  }

  /// Updates optional reflection fields on a finalized focus session.
  Future<void> saveReflection(
    String sessionId, {
    String? quality,
    String? note,
  }) async {
    await _repository.updateSessionReflection(
      sessionId,
      quality: quality,
      note: note,
    );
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
        final creditedUtc = (session.endedAt ?? session.startedAt).toUtc();
        if (!creditedUtc.isBefore(startUtc) && creditedUtc.isBefore(endUtc)) {
          total += session.actualMinutes;
        }
      }
    }
    return total;
  }

  void _enterRunning(FocusSession session) {
    _lastCheckpointMinute = session.actualMinutes;

    final remaining = _remainingFor(session);
    if (!session.isPaused && remaining <= Duration.zero) {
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
          isPaused: session.isPaused,
          pausedRemaining: session.isPaused ? remaining : null,
        ),
      );
    }

    // A paused block never ticks or completes itself.
    if (session.isPaused) return;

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
      // App is open and timer reached 00:00 (100% focused): complete cleanly.
      unawaited(finishBlock());
      return;
    }

    final elapsed = _elapsedMinutesFor(session).clamp(0, session.plannedMinutes);
    if (elapsed > _lastCheckpointMinute) {
      _lastCheckpointMinute = elapsed;
      unawaited(
        _repository.checkpointRunningSession(
          session.id,
          actualMinutes: elapsed,
        ),
      );
    }

    emit(
      FocusRunning(
        session: session,
        remainingDuration: remaining,
        activeTaskTitle: _activeTaskTitle,
        todayFocusedMinutes: _todayCompletedMinutes + elapsed,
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

  Duration _remainingFor(FocusSession session) =>
      session.remainingFocused(_clock.now().toUtc());

  int _elapsedMinutesFor(FocusSession session) => session
      .elapsedFocused(_clock.now().toUtc())
      .inMinutes
      .clamp(0, session.plannedMinutes);

  void _resetPauseTracking() {
    _lastCheckpointMinute = 0;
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
