import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../database/local_database.dart';
import 'sync_summary.dart';
import 'synced_row_engine.dart';

/// Synchronizes all companion SQLite tables with Supabase PostgREST using
/// composite `(user_id, <local_pk>)` conflict keys and LWW timestamps.
class CompanionTableSyncService {
  CompanionTableSyncService({
    required Dio dio,
    required LocalDatabase localDatabase,
    required SyncedRowEngine syncEngine,
    required Future<String?> Function() getUserId,
    Future<bool> Function()? isCodeforcesEnabled,
  }) : _dio = dio,
       _localDatabase = localDatabase,
       _syncEngine = syncEngine,
       _getUserId = getUserId,
       _isCodeforcesEnabled = isCodeforcesEnabled;

  static const int _pageSize = 500;
  static const String _pushCursorPrefix = 'sync.cursor.push.';
  static const String _pullCursorPrefix = 'sync.cursor.pull.';
  static const String lastSummarySettingKey = 'sync.last_summary';

  static const List<SyncedTable> _coreTables = [
    SyncedTable.focusSessions,
    SyncedTable.proofEvents,
    SyncedTable.dailyPlan,
    SyncedTable.unlocks,
    SyncedTable.habits,
    SyncedTable.habitLogs,
    SyncedTable.dailyStats,
    SyncedTable.streakFreezes,
  ];

  static const List<SyncedTable> _codeforcesTables = [
    SyncedTable.cfProblems,
    SyncedTable.cfSubmissions,
  ];

  final Dio _dio;
  final LocalDatabase _localDatabase;
  final SyncedRowEngine _syncEngine;
  final Future<String?> Function() _getUserId;
  final Future<bool> Function()? _isCodeforcesEnabled;

  Future<List<TableSyncOutcome>>? _inFlight;
  bool _resyncRequested = false;
  int _sessionEpoch = 0;
  bool _lastPullIncomplete = false;

  /// True when the latest companion sync cycle errored on any table or stopped
  /// early due to auth expiry. Reset to `false` only after a complete pull.
  bool get lastPullIncomplete => _lastPullIncomplete;

  bool _isStale(int epoch) => epoch != _sessionEpoch;

  /// Cancels any queued companion resync and invalidates in-flight runs so
  /// sign-out / account-switch never writes previous-user rows into a new DB.
  Future<void> cancelAndReset() async {
    _sessionEpoch++;
    _resyncRequested = false;
    _lastPullIncomplete = false;
    final inFlight = _inFlight;
    if (inFlight != null) {
      try {
        await inFlight;
      } catch (_) {}
    }
  }

  final _updatedTablesController = StreamController<Set<String>>.broadcast();

  /// Broadcasts table names that received at least one pulled row during a sync.
  Stream<Set<String>> get onTablesUpdated => _updatedTablesController.stream;

  /// Pushes and pulls all enabled companion tables for the signed-in user.
  ///
  /// Concurrent calls coalesce into the active run plus at most one trailing
  /// pass. A `401` response aborts the remaining tables immediately. Other
  /// HTTP or network errors are isolated per table in [TableSyncOutcome.error].
  Future<List<TableSyncOutcome>> syncAll() {
    final existing = _inFlight;
    if (existing != null) {
      _resyncRequested = true;
      return existing;
    }
    final run = _runCoalescedSync();
    _inFlight = run;
    return run;
  }

  Future<List<TableSyncOutcome>> _runCoalescedSync() async {
    final epoch = _sessionEpoch;
    try {
      var outcomes = await _syncAllOnce(epoch: epoch);
      if (_resyncRequested && !_isStale(epoch)) {
        _resyncRequested = false;
        outcomes = await _syncAllOnce(epoch: epoch);
      }
      return outcomes;
    } finally {
      _inFlight = null;
      _resyncRequested = false;
    }
  }

  Future<List<TableSyncOutcome>> _syncAllOnce({required int epoch}) async {
    if (_isStale(epoch)) return const [];
    // Never fire HTTP calls against an unconfigured empty base URL (e.g.
    // release Web built without SUPABASE_URL / SUPABASE_ANON_KEY), which
    // otherwise fails immediately with `'focus blocks: offline'`.
    if (_dio.options.baseUrl.trim().isEmpty) {
      return const [];
    }
    final userId = await _getUserId();
    if (_isStale(epoch) || userId == null || userId.isEmpty) {
      return const [];
    }

    final tables = <SyncedTable>[..._coreTables];
    if (_isCodeforcesEnabled != null && await _isCodeforcesEnabled()) {
      tables.addAll(_codeforcesTables);
    }
    if (_isStale(epoch)) return const [];

    final outcomes = <TableSyncOutcome>[];
    var cycleHadError = false;
    for (final table in tables) {
      if (_isStale(epoch)) return const [];
      var pushed = 0;
      var pulled = 0;
      try {
        pushed = await _pushTable(table, userId);
        if (_isStale(epoch)) return const [];
        pulled = await _pullTable(table, userId);
        if (_isStale(epoch)) return const [];
        outcomes.add(
          TableSyncOutcome(
            table: table.tableName,
            label: TableSyncOutcome.labelFor(table.tableName),
            pushed: pushed,
            pulled: pulled,
          ),
        );
      } on _AuthExpiredException {
        cycleHadError = true;
        outcomes.add(
          TableSyncOutcome(
            table: table.tableName,
            label: TableSyncOutcome.labelFor(table.tableName),
            pushed: pushed,
            pulled: pulled,
            error: 'unauthorized',
          ),
        );
        break;
      } on DioException catch (e) {
        cycleHadError = true;
        if (e.response?.statusCode == 401) {
          outcomes.add(
            TableSyncOutcome(
              table: table.tableName,
              label: TableSyncOutcome.labelFor(table.tableName),
              pushed: pushed,
              pulled: pulled,
              error: 'unauthorized',
            ),
          );
          break;
        }
        outcomes.add(
          TableSyncOutcome(
            table: table.tableName,
            label: TableSyncOutcome.labelFor(table.tableName),
            pushed: pushed,
            pulled: pulled,
            error: _formatDioError(e),
          ),
        );
      } catch (e) {
        cycleHadError = true;
        outcomes.add(
          TableSyncOutcome(
            table: table.tableName,
            label: TableSyncOutcome.labelFor(table.tableName),
            pushed: pushed,
            pulled: pulled,
            error: _formatGenericError(e),
          ),
        );
      }
    }

    if (_isStale(epoch)) return const [];
    _lastPullIncomplete = cycleHadError;

    final updatedTables = {
      for (final o in outcomes)
        if (o.pulled > 0) o.table,
    };
    if (updatedTables.isNotEmpty && !_updatedTablesController.isClosed) {
      _updatedTablesController.add(updatedTables);
    }

    return outcomes;
  }

  /// Persists the latest [FullSyncSummary] in `app_settings`.
  Future<void> saveSummary(FullSyncSummary summary) async {
    await _localDatabase.setSetting(
      lastSummarySettingKey,
      jsonEncode(summary.toJson()),
    );
  }

  /// Loads the latest persisted [FullSyncSummary] from `app_settings`.
  Future<FullSyncSummary?> loadLastSummary() async {
    final raw = await _localDatabase.getSetting(lastSummarySettingKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return FullSyncSummary.fromJson(decoded);
      }
      if (decoded is Map) {
        return FullSyncSummary.fromJson(Map<String, dynamic>.from(decoded));
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<int> _pushTable(SyncedTable table, String userId) async {
    final pushCursorKey = '$_pushCursorPrefix${table.tableName}';
    final rawRows = table.hasSyncFlag
        ? await _syncEngine.pendingRows(table)
        : await _syncEngine.getRowsSince(
            table,
            await _localDatabase.getSetting(pushCursorKey),
          );
    // Keep actively running timers local to their device so simultaneous
    // timers on mobile and web never conflict; push once completed/abandoned.
    final rows = table.tableName == LocalDatabase.focusSessionsTable
        ? rawRows.where((r) => r['status'] != 'running').toList()
        : rawRows;

    if (rows.isEmpty) return 0;

    var pushedCount = 0;
    for (var i = 0; i < rows.length; i += _pageSize) {
      final end = (i + _pageSize < rows.length) ? i + _pageSize : rows.length;
      final chunk = rows.sublist(i, end);

      final payload = chunk.map((row) {
        final copy = Map<String, Object?>.from(row);
        copy.remove('is_synced');
        copy['user_id'] = userId;
        return copy;
      }).toList();

      final response = await _dio.post<Object?>(
        '/rest/v1/${table.tableName}',
        queryParameters: {'on_conflict': 'user_id,${table.primaryKey}'},
        data: payload,
        options: Options(
          headers: const {
            'Prefer': 'resolution=merge-duplicates,return=minimal',
          },
          // Let HTTP 401 trigger AuthInterceptor token refresh instead of
          // treating it as a normal response and failing all 8 tables.
          validateStatus: (status) =>
              status != null && status != 401 && status < 500,
        ),
      );

      final statusCode = response.statusCode ?? 0;
      if (statusCode == 401) {
        throw const _AuthExpiredException();
      }
      if (statusCode < 200 || statusCode >= 300) {
        throw _HttpStatusException(statusCode);
      }

      if (table.hasSyncFlag) {
        final keys = <Object>[];
        final expectedVersions = <Object, String>{};
        for (final row in chunk) {
          final key = row[table.primaryKey];
          final version = row[table.versionColumn];
          if (key is Object && version is String) {
            keys.add(key);
            expectedVersions[key] = version;
          }
        }
        await _syncEngine.markSyncedBatch(
          table,
          keys,
          expectedVersions: expectedVersions,
        );
      } else {
        final latestVersion = chunk.last[table.versionColumn];
        if (latestVersion is String && latestVersion.isNotEmpty) {
          await _localDatabase.setSetting(
            pushCursorKey,
            SyncedRowEngine.normalizeIsoUtc(latestVersion),
          );
        }
      }

      pushedCount += chunk.length;
    }

    return pushedCount;
  }

  Future<int> _pullTable(SyncedTable table, String userId) async {
    final pullCursorKey = '$_pullCursorPrefix${table.tableName}';
    final allowedColumns = await _localDatabase.getTableColumns(
      table.tableName,
    );
    var cursor = await _localDatabase.getSetting(pullCursorKey);
    var pulledCount = 0;

    while (true) {
      final queryParams = <String, Object?>{
        'user_id': 'eq.$userId',
        'order': '${table.versionColumn}.asc,${table.primaryKey}.asc',
        'limit': _pageSize,
      };
      if (cursor != null && cursor.isNotEmpty) {
        final sepIndex = cursor.indexOf('|');
        if (sepIndex > 0 && sepIndex < cursor.length - 1) {
          final v = SyncedRowEngine.normalizeIsoUtc(
            cursor.substring(0, sepIndex),
          );
          final pk = cursor.substring(sepIndex + 1);
          queryParams['or'] =
              '(${table.versionColumn}.gt.$v,and(${table.versionColumn}.eq.$v,${table.primaryKey}.gt.$pk))';
        } else {
          queryParams[table.versionColumn] =
              'gte.${SyncedRowEngine.normalizeIsoUtc(cursor)}';
        }
      }

      final response = await _dio.get<Object?>(
        '/rest/v1/${table.tableName}',
        queryParameters: queryParams,
        options: Options(
          // Let HTTP 401 trigger AuthInterceptor token refresh instead of
          // treating it as a normal response and failing all 8 tables.
          validateStatus: (status) =>
              status != null && status != 401 && status < 500,
        ),
      );

      final statusCode = response.statusCode ?? 0;
      if (statusCode == 401) {
        throw const _AuthExpiredException();
      }
      if (statusCode < 200 || statusCode >= 300) {
        throw _HttpStatusException(statusCode);
      }

      final rawList = response.data;
      if (rawList is! List || rawList.isEmpty) {
        break;
      }

      final normalizedRows = <Map<String, Object?>>[];
      String? lastVersion;
      String? lastPk;
      for (final item in rawList) {
        if (item is! Map) continue;
        final row = Map<String, Object?>.from(item);
        row.remove('user_id');
        // Item 14: ignore unknown server columns so schema additions never
        // stall pull pagination on older clients.
        row.removeWhere((col, _) => !allowedColumns.contains(col));
        if (table.hasSyncFlag) {
          row['is_synced'] = 1;
        }
        final version = row[table.versionColumn];
        String? normalizedVersion;
        if (version is String && version.isNotEmpty) {
          normalizedVersion = SyncedRowEngine.normalizeIsoUtc(version);
          row[table.versionColumn] = normalizedVersion;
        }
        final pk = row[table.primaryKey];
        if (table.tableName == LocalDatabase.focusSessionsTable &&
            row['status'] == 'running') {
          if (normalizedVersion != null) {
            lastVersion = normalizedVersion;
            if (pk != null) lastPk = pk.toString();
          }
          continue;
        }
        if (normalizedVersion != null && pk != null) {
          lastVersion = normalizedVersion;
          lastPk = pk.toString();
        }
        normalizedRows.add(row);
      }

      if (normalizedRows.isNotEmpty) {
        await _syncEngine.upsertBatch(table, normalizedRows);
        pulledCount += normalizedRows.length;
      }

      if (lastVersion != null &&
          lastVersion.isNotEmpty &&
          lastPk != null &&
          lastPk.isNotEmpty) {
        cursor = '$lastVersion|$lastPk';
        await _localDatabase.setSetting(pullCursorKey, cursor);
      }

      if (rawList.length < _pageSize) {
        break;
      }
    }

    return pulledCount;
  }

  /// Pushes all enabled companion tables and returns remaining unsynced row
  /// counts keyed by human-readable label (e.g. 'Focus sessions': 2).
  Future<({Map<String, int> remainingByKind, String? error})>
  pushAllAndCountRemaining() async {
    final outcomes = await syncAll();
    final outcomeByTable = {for (final o in outcomes) o.table: o};

    final tables = <SyncedTable>[..._coreTables];
    if (_isCodeforcesEnabled != null && await _isCodeforcesEnabled()) {
      tables.addAll(_codeforcesTables);
    }

    final remaining = <String, int>{};
    String? firstError;

    for (final table in tables) {
      final outcome = outcomeByTable[table.tableName];
      if (outcome?.error != null) {
        firstError ??= outcome!.error;
      }

      var count = 0;
      if (table.hasSyncFlag) {
        final pending = await _syncEngine.pendingRows(table);
        count = table.tableName == LocalDatabase.focusSessionsTable
            ? pending.where((r) => r['status'] != 'running').length
            : pending.length;
      } else if (outcome == null || outcome.error != null) {
        final cursor = await _localDatabase.getSetting(
          '$_pushCursorPrefix${table.tableName}',
        );
        final rows = await _syncEngine.getRowsSince(table, cursor);
        count = rows.length;
      }

      if (count > 0) {
        remaining[TableSyncOutcome.labelFor(table.tableName)] = count;
      }
    }

    return (remainingByKind: remaining, error: firstError);
  }

  String _formatDioError(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'timeout';
      case DioExceptionType.connectionError:
        return 'network unreachable';
      case DioExceptionType.badResponse:
        final status = error.response?.statusCode;
        return status != null ? 'HTTP $status' : 'server error';
      default:
        return 'network error';
    }
  }

  String _formatGenericError(Object error) {
    if (error is _HttpStatusException) {
      return 'HTTP ${error.statusCode}';
    }
    return 'sync error';
  }
}

class _AuthExpiredException implements Exception {
  const _AuthExpiredException();
}

class _HttpStatusException implements Exception {
  const _HttpStatusException(this.statusCode);
  final int statusCode;
}
