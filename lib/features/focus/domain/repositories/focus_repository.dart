import '../../../../core/errors/failures.dart';
import '../entities/focus_session.dart';

/// Persistence contract for focus and contest timer sessions.
abstract class FocusRepository {
  Future<({Failure? failure, FocusSession? value})> startSession({
    String? taskId,
    int plannedMinutes = 50,
    String kind = FocusSession.kindFocus,
  });

  Future<({Failure? failure, FocusSession? value})> finishSession(
    String id, {
    int? actualMinutes,
  });

  Future<({Failure? failure, FocusSession? value})> abandonSession(
    String id, {
    required int actualMinutes,
  });

  Future<({Failure? failure, FocusSession? value})> pauseSession(String id);

  Future<({Failure? failure, FocusSession? value})> resumeSession(String id);

  /// Persists the live elapsed minutes for a running session without flipping
  /// `is_synced` or triggering a server push (Rule 2 safe).
  Future<void> checkpointRunningSession(
    String id, {
    required int actualMinutes,
  });

  /// Updates reflection fields strictly on a finalized (`status != 'running'`)
  /// focus session so Rule 2 is always preserved.
  Future<void> updateSessionReflection(
    String id, {
    String? quality,
    String? note,
  });

  Future<({Failure? failure, FocusSession? value})> getRunningSession();

  Future<({Failure? failure, List<FocusSession>? value})> getSessionsForDay(
    DateTime localDay,
  );

  Future<({Failure? failure, List<FocusSession>? value})> getAllSessions();

  Future<({Failure? failure, List<FocusSession>? value})>
  reconcileExpiredSessions();
}
