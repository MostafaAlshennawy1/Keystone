import 'package:uuid/uuid.dart';

import '../../../../core/database/local_database.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/sync/synced_row_engine.dart';
import '../../../../core/time/clock.dart';
import '../../domain/entities/focus_session.dart';
import '../../domain/repositories/focus_repository.dart';

/// SQLite-backed implementation of [FocusRepository] using [SyncedRowEngine].
class FocusRepositoryImpl implements FocusRepository {
  FocusRepositoryImpl({
    required LocalDatabase database,
    required SyncedRowEngine syncEngine,
    required Clock clock,
    Uuid? uuid,
  }) : _database = database,
       _syncEngine = syncEngine,
       _clock = clock,
       _uuid = uuid ?? const Uuid();

  final LocalDatabase _database;
  final SyncedRowEngine _syncEngine;
  final Clock _clock;
  final Uuid _uuid;

  @override
  Future<({Failure? failure, FocusSession? value})> startSession({
    String? taskId,
    int plannedMinutes = 50,
    String kind = FocusSession.kindFocus,
  }) async {
    if (plannedMinutes <= 0) {
      return (
        failure: const CacheFailure(
          message: 'Planned minutes must be greater than zero.',
        ),
        value: null,
      );
    }

    try {
      final reconciled = await reconcileExpiredSessions();
      if (reconciled.failure != null) {
        return (failure: reconciled.failure, value: null);
      }

      final running = await getRunningSession();
      if (running.failure != null) {
        return (failure: running.failure, value: null);
      }
      if (running.value != null) {
        return (
          failure: const CacheFailure(
            message: 'A focus session is already running.',
          ),
          value: null,
        );
      }

      final nowUtc = _clock.now().toUtc();
      final session = FocusSession(
        id: _uuid.v4(),
        taskId: taskId,
        startedAt: nowUtc,
        plannedMinutes: plannedMinutes,
        actualMinutes: 0,
        status: FocusSession.statusRunning,
        kind: kind,
        updatedAt: nowUtc,
        isSynced: false,
        isDeleted: false,
      );

      await _syncEngine.upsertRow(SyncedTable.focusSessions, session.toRow());
      return (failure: null, value: session);
    } catch (e) {
      return (
        failure: CacheFailure(message: 'Failed to start focus session: $e'),
        value: null,
      );
    }
  }

  @override
  Future<({Failure? failure, FocusSession? value})> finishSession(
    String id, {
    int? actualMinutes,
  }) async {
    try {
      final existing = await _findSessionById(id);
      if (existing == null) {
        return (
          failure: CacheFailure(message: 'Focus session "$id" not found.'),
          value: null,
        );
      }

      final nowUtc = _clock.now().toUtc();
      final elapsedMinutes = nowUtc
          .difference(existing.startedAt.toUtc())
          .inMinutes;
      final resolvedActual = (actualMinutes ?? elapsedMinutes) < 0
          ? 0
          : (actualMinutes ?? elapsedMinutes);

      final updated = existing.copyWith(
        endedAt: nowUtc,
        actualMinutes: resolvedActual,
        status: FocusSession.statusCompleted,
        updatedAt: nowUtc,
        isSynced: false,
      );

      await _syncEngine.upsertRow(SyncedTable.focusSessions, updated.toRow());
      return (failure: null, value: updated);
    } catch (e) {
      return (
        failure: CacheFailure(message: 'Failed to finish focus session: $e'),
        value: null,
      );
    }
  }

  @override
  Future<({Failure? failure, FocusSession? value})> abandonSession(
    String id, {
    required int actualMinutes,
  }) async {
    try {
      final existing = await _findSessionById(id);
      if (existing == null) {
        return (
          failure: CacheFailure(message: 'Focus session "$id" not found.'),
          value: null,
        );
      }

      final nowUtc = _clock.now().toUtc();
      final sanitizedMinutes = actualMinutes < 0 ? 0 : actualMinutes;

      final updated = existing.copyWith(
        endedAt: nowUtc,
        actualMinutes: sanitizedMinutes,
        status: FocusSession.statusAbandoned,
        updatedAt: nowUtc,
        isSynced: false,
      );

      await _syncEngine.upsertRow(SyncedTable.focusSessions, updated.toRow());
      return (failure: null, value: updated);
    } catch (e) {
      return (
        failure: CacheFailure(message: 'Failed to abandon focus session: $e'),
        value: null,
      );
    }
  }

  @override
  Future<({Failure? failure, FocusSession? value})> getRunningSession() async {
    try {
      final db = await _database.database;
      final List<Map<String, Object?>> rows = await db.query(
        LocalDatabase.focusSessionsTable,
        where: 'status = ? AND is_deleted = 0',
        whereArgs: const [FocusSession.statusRunning],
        orderBy: 'started_at DESC',
        limit: 1,
      );
      if (rows.isEmpty) {
        return (failure: null, value: null);
      }
      return (failure: null, value: FocusSession.fromRow(rows.first));
    } catch (e) {
      return (
        failure: CacheFailure(message: 'Failed to load running session: $e'),
        value: null,
      );
    }
  }

  @override
  Future<({Failure? failure, List<FocusSession>? value})> getSessionsForDay(
    DateTime localDay,
  ) async {
    try {
      final startLocal = DateTime(localDay.year, localDay.month, localDay.day);
      final endLocal = startLocal.add(const Duration(days: 1));
      final startUtcIso = startLocal.toUtc().toIso8601String();
      final endUtcIso = endLocal.toUtc().toIso8601String();

      final db = await _database.database;
      final List<Map<String, Object?>> rows = await db.query(
        LocalDatabase.focusSessionsTable,
        where: 'is_deleted = 0 AND started_at >= ? AND started_at < ?',
        whereArgs: [startUtcIso, endUtcIso],
        orderBy: 'started_at ASC',
      );

      return (
        failure: null,
        value: rows.map(FocusSession.fromRow).toList(growable: false),
      );
    } catch (e) {
      return (
        failure: CacheFailure(message: 'Failed to load sessions for day: $e'),
        value: null,
      );
    }
  }

  @override
  Future<({Failure? failure, List<FocusSession>? value})>
  getAllSessions() async {
    try {
      final db = await _database.database;
      final List<Map<String, Object?>> rows = await db.query(
        LocalDatabase.focusSessionsTable,
        where: 'is_deleted = 0',
        orderBy: 'started_at DESC',
      );
      return (
        failure: null,
        value: rows.map(FocusSession.fromRow).toList(growable: false),
      );
    } catch (e) {
      return (
        failure: CacheFailure(message: 'Failed to load focus sessions: $e'),
        value: null,
      );
    }
  }

  @override
  Future<({Failure? failure, List<FocusSession>? value})>
  reconcileExpiredSessions() async {
    try {
      final db = await _database.database;
      final List<Map<String, Object?>> rows = await db.query(
        LocalDatabase.focusSessionsTable,
        where: 'status = ? AND is_deleted = 0',
        whereArgs: const [FocusSession.statusRunning],
      );

      final nowUtc = _clock.now().toUtc();
      final reconciled = <FocusSession>[];
      final rowsToUpsert = <Map<String, Object?>>[];

      for (final row in rows) {
        final session = FocusSession.fromRow(row);
        final plannedEndUtc = session.plannedEndAt;
        if (!nowUtc.isBefore(plannedEndUtc)) {
          final completed = session.copyWith(
            status: FocusSession.statusCompleted,
            actualMinutes: session.plannedMinutes,
            endedAt: plannedEndUtc,
            updatedAt: nowUtc,
            isSynced: false,
          );
          reconciled.add(completed);
          rowsToUpsert.add(completed.toRow());
        }
      }

      if (rowsToUpsert.isNotEmpty) {
        await _syncEngine.upsertBatch(SyncedTable.focusSessions, rowsToUpsert);
      }

      return (failure: null, value: reconciled);
    } catch (e) {
      return (
        failure: CacheFailure(
          message: 'Failed to reconcile expired focus sessions: $e',
        ),
        value: null,
      );
    }
  }

  Future<FocusSession?> _findSessionById(String id) async {
    final db = await _database.database;
    final List<Map<String, Object?>> rows = await db.query(
      LocalDatabase.focusSessionsTable,
      where: 'id = ? AND is_deleted = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return FocusSession.fromRow(rows.first);
  }
}
