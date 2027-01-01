import 'package:sqflite/sqflite.dart' show DatabaseException, DatabaseExecutor;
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
      final db = await _database.database;
      return await db.transaction((txn) async {
        await _reconcileExpiredInExecutor(txn);

        final runningRows = await txn.query(
          LocalDatabase.focusSessionsTable,
          where: 'status = ? AND is_deleted = 0',
          whereArgs: const [FocusSession.statusRunning],
          limit: 1,
        );
        if (runningRows.isNotEmpty) {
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
          pausedAt: null,
          pausedSeconds: 0,
          updatedAt: nowUtc,
          isSynced: false,
          isDeleted: false,
        );

        await _syncEngine.upsertBatchInTransaction(
          txn,
          SyncedTable.focusSessions,
          [session.toRow()],
        );
        return (failure: null, value: session);
      });
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        return (
          failure: const CacheFailure(
            message: 'A focus session is already running.',
          ),
          value: null,
        );
      }
      return (
        failure: CacheFailure(message: 'Failed to start focus session: $e'),
        value: null,
      );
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
      final elapsedMinutes = existing.elapsedFocused(nowUtc).inMinutes;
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
  Future<({Failure? failure, FocusSession? value})> pauseSession(
    String id,
  ) async {
    try {
      final existing = await _findSessionById(id);
      if (existing == null || !existing.isRunning) {
        return (
          failure: CacheFailure(
            message: 'Running focus session "$id" not found.',
          ),
          value: null,
        );
      }
      if (existing.isPaused) return (failure: null, value: existing);

      final nowUtc = _clock.now().toUtc();
      final elapsedMins = existing
          .elapsedFocused(nowUtc)
          .inMinutes
          .clamp(0, existing.plannedMinutes);
      final updated = existing.copyWith(
        pausedAt: nowUtc,
        actualMinutes: elapsedMins,
        updatedAt: nowUtc,
        isSynced: false,
      );
      await _syncEngine.upsertRow(SyncedTable.focusSessions, updated.toRow());
      return (failure: null, value: updated);
    } catch (e) {
      return (
        failure: CacheFailure(message: 'Failed to pause focus session: $e'),
        value: null,
      );
    }
  }

  @override
  Future<({Failure? failure, FocusSession? value})> resumeSession(
    String id,
  ) async {
    try {
      final existing = await _findSessionById(id);
      if (existing == null || !existing.isRunning) {
        return (
          failure: CacheFailure(
            message: 'Running focus session "$id" not found.',
          ),
          value: null,
        );
      }
      if (!existing.isPaused) return (failure: null, value: existing);

      final nowUtc = _clock.now().toUtc();
      final deltaSeconds = nowUtc
          .difference(existing.pausedAt!.toUtc())
          .inSeconds;
      final addedSeconds = deltaSeconds > 0 ? deltaSeconds : 0;
      final updated = existing.copyWith(
        pausedAt: null,
        pausedSeconds: existing.pausedSeconds + addedSeconds,
        updatedAt: nowUtc,
        isSynced: false,
      );
      await _syncEngine.upsertRow(SyncedTable.focusSessions, updated.toRow());
      return (failure: null, value: updated);
    } catch (e) {
      return (
        failure: CacheFailure(message: 'Failed to resume focus session: $e'),
        value: null,
      );
    }
  }

  @override
  Future<void> checkpointRunningSession(
    String id, {
    required int actualMinutes,
  }) async {
    try {
      final db = await _database.database;
      final clamped = actualMinutes < 0 ? 0 : actualMinutes;
      // Guard strictly to active running sessions and NEVER flip is_synced = 0
      // so checkpoints stay local-only and never trigger fake pending counts.
      await db.rawUpdate(
        '''
        UPDATE ${LocalDatabase.focusSessionsTable}
        SET actual_minutes = CASE WHEN actual_minutes < ? THEN ? ELSE actual_minutes END
        WHERE id = ? AND status = ? AND is_deleted = 0
        ''',
        <Object?>[clamped, clamped, id, FocusSession.statusRunning],
      );
    } catch (_) {
      // Best-effort checkpoint; never disrupt an active focus session.
    }
  }

  @override
  Future<void> updateSessionReflection(
    String id, {
    String? quality,
    String? note,
  }) async {
    final db = await _database.database;
    final nowIso = SyncedRowEngine.normalizeIsoUtc(
      _clock.now().toUtc().toIso8601String(),
    );
    // Rule 2 safe: ONLY update finalized sessions (never status = 'running').
    await db.rawUpdate(
      '''
      UPDATE ${LocalDatabase.focusSessionsTable}
      SET focus_quality = ?, reflection_note = ?, updated_at = ?, is_synced = 0
      WHERE id = ? AND status != ? AND is_deleted = 0
      ''',
      <Object?>[quality, note, nowIso, id, FocusSession.statusRunning],
    );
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
        // Item 29: credit overnight sessions to the day they ended.
        where:
            'is_deleted = 0 AND COALESCE(ended_at, started_at) >= ? AND COALESCE(ended_at, started_at) < ?',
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
      final reconciled = await _reconcileExpiredInExecutor(db);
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

  Future<List<FocusSession>> _reconcileExpiredInExecutor(
    DatabaseExecutor executor,
  ) async {
    final List<Map<String, Object?>> rows = await executor.query(
      LocalDatabase.focusSessionsTable,
      where: 'status = ? AND is_deleted = 0',
      whereArgs: const [FocusSession.statusRunning],
    );

    final nowUtc = _clock.now().toUtc();
    final reconciled = <FocusSession>[];
    final rowsToUpsert = <Map<String, Object?>>[];

    for (final row in rows) {
      final session = FocusSession.fromRow(row);
      // Item 10: a paused block never expires or completes itself.
      if (session.isPaused) continue;

      final plannedEndUtc = session.plannedEndAt;
      if (!nowUtc.isBefore(plannedEndUtc)) {
        // Item 10: an unpaused block whose planned end passed while the app
        // was closed ends as abandoned with the actual minutes focused before
        // it was abandoned (not full planned minutes).
        final actualMinutes = session.actualMinutes.clamp(
          0,
          session.plannedMinutes,
        );
        final abandoned = session.copyWith(
          status: FocusSession.statusAbandoned,
          actualMinutes: actualMinutes,
          endedAt: plannedEndUtc,
          updatedAt: nowUtc,
          isSynced: false,
        );
        reconciled.add(abandoned);
        rowsToUpsert.add(abandoned.toRow());
      }
    }

    if (rowsToUpsert.isNotEmpty) {
      await _syncEngine.upsertBatchInTransaction(
        executor,
        SyncedTable.focusSessions,
        rowsToUpsert,
      );
    }

    return reconciled;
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
