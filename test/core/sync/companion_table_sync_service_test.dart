import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/core/sync/companion_table_sync_service.dart';
import 'package:syncpulse/core/sync/sync_summary.dart';
import 'package:syncpulse/core/sync/synced_row_engine.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(
  Object body, {
  int statusCode = 200,
}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

ResponseBody _emptyResponse({int statusCode = 201}) {
  return ResponseBody.fromString('', statusCode);
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late LocalDatabase localDb;
  late SyncedRowEngine engine;

  setUp(() {
    localDb = LocalDatabase(
      databaseFactoryOverride: databaseFactoryFfi,
      databasePathOverride: inMemoryDatabasePath,
    );
    engine = SyncedRowEngine(localDb);
  });

  tearDown(() async {
    await localDb.close();
  });

  Dio createDio(_StubAdapter adapter) {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.supabase.co'));
    dio.httpClientAdapter = adapter;
    return dio;
  }

  group('CompanionTableSyncService', () {
    test(
      'pushes pending rows with user_id & composite PK and pulls remote rows',
      () async {
        const userId = 'user-abc';
        final db = await localDb.database;
        await db.insert(LocalDatabase.focusSessionsTable, {
          'id': 'fs-local-1',
          'task_id': 'task-1',
          'started_at': '2026-04-01T08:00:00.000Z',
          'ended_at': '2026-04-01T08:50:00.000Z',
          'planned_minutes': 50,
          'actual_minutes': 50,
          'status': 'completed',
          'kind': 'focus',
          'is_synced': 0,
          'is_deleted': 0,
          'updated_at': '2026-04-01T08:50:00.000Z',
        });

        final adapter = _StubAdapter((options) async {
          if (options.method == 'POST' &&
              options.path == '/rest/v1/focus_sessions') {
            return _emptyResponse(statusCode: 201);
          }
          if (options.method == 'GET' &&
              options.path == '/rest/v1/focus_sessions') {
            return _jsonResponse([
              {
                'user_id': userId,
                'id': 'fs-remote-1',
                'task_id': null,
                'started_at': '2026-04-02T09:00:00.000Z',
                'ended_at': '2026-04-02T09:25:00.000Z',
                'planned_minutes': 25,
                'actual_minutes': 25,
                'status': 'completed',
                'kind': 'focus',
                'is_deleted': 0,
                'updated_at': '2026-04-02T09:25:00.000Z',
              },
            ]);
          }
          return _jsonResponse([]);
        });

        final service = CompanionTableSyncService(
          dio: createDio(adapter),
          localDatabase: localDb,
          syncEngine: engine,
          getUserId: () async => userId,
        );

        final outcomes = await service.syncAll();

        final focusOutcome = outcomes.firstWhere(
          (o) => o.table == LocalDatabase.focusSessionsTable,
        );
        expect(focusOutcome.pushed, 1);
        expect(focusOutcome.pulled, 1);
        expect(focusOutcome.hasError, isFalse);

        // Verify POST payload & headers
        final postReq = adapter.requests.firstWhere(
          (r) =>
              r.method == 'POST' && r.path == '/rest/v1/focus_sessions',
        );
        expect(postReq.queryParameters['on_conflict'], 'user_id,id');
        expect(
          postReq.headers['Prefer'],
          'resolution=merge-duplicates,return=minimal',
        );
        final payload = postReq.data as List<Map<String, Object?>>;
        expect(payload, hasLength(1));
        expect(payload.first['user_id'], userId);
        expect(payload.first.containsKey('is_synced'), isFalse);

        // Verify local row marked synced and remote row inserted with is_synced=1
        final localRow = await db.query(
          LocalDatabase.focusSessionsTable,
          where: 'id = ?',
          whereArgs: ['fs-local-1'],
        );
        expect(localRow.first['is_synced'], 1);

        final remoteRow = await db.query(
          LocalDatabase.focusSessionsTable,
          where: 'id = ?',
          whereArgs: ['fs-remote-1'],
        );
        expect(remoteRow, hasLength(1));
        expect(remoteRow.first['is_synced'], 1);

        // Verify composite pull cursor saved
        expect(
          await localDb.getSetting('sync.cursor.pull.focus_sessions'),
          '2026-04-02T09:25:00.000000Z|fs-remote-1',
        );

        // Second sync sends composite keyset OR filter and tie-breaking order on GET
        await service.syncAll();
        final secondGet = adapter.requests.lastWhere(
          (r) => r.method == 'GET' && r.path == '/rest/v1/focus_sessions',
        );
        expect(secondGet.queryParameters['order'], 'updated_at.asc,id.asc');
        expect(
          secondGet.queryParameters['or'],
          '(updated_at.gt.2026-04-02T09:25:00.000000Z,and(updated_at.eq.2026-04-02T09:25:00.000000Z,id.gt.fs-remote-1))',
        );
      },
    );

    test('uses push cursor for tables without is_synced flag', () async {
      const userId = 'user-cursor';
      final db = await localDb.database;
      await db.insert(LocalDatabase.dailyStatsTable, {
        'day': '2026-04-01',
        'focus_minutes': 50,
        'solves': 2,
        'tasks_done': 3,
        'points': 100,
        'rating': 850,
        'is_work_day': 1,
        'froze': 0,
        'computed_at': '2026-04-01T20:00:00.000Z',
      });

      final pushedDays = <String>[];
      final adapter = _StubAdapter((options) async {
        if (options.method == 'POST' &&
            options.path == '/rest/v1/daily_stats') {
          expect(options.queryParameters['on_conflict'], 'user_id,day');
          final rows = options.data as List<Map<String, Object?>>;
          for (final row in rows) {
            pushedDays.add(row['day'] as String);
          }
          return _emptyResponse(statusCode: 201);
        }
        return _jsonResponse([]);
      });

      final service = CompanionTableSyncService(
        dio: createDio(adapter),
        localDatabase: localDb,
        syncEngine: engine,
        getUserId: () async => userId,
      );

      // First push sends 2026-04-01
      await service.syncAll();
      expect(pushedDays, ['2026-04-01']);
      expect(
        await localDb.getSetting('sync.cursor.push.daily_stats'),
        '2026-04-01T20:00:00.000000Z',
      );

      // Second push uses inclusive >= cursor so boundary row is safely re-upserted
      pushedDays.clear();
      await service.syncAll();
      expect(pushedDays, ['2026-04-01']);

      // Insert a newer row; boundary row + newer row are pushed in ascending order
      await db.insert(LocalDatabase.dailyStatsTable, {
        'day': '2026-04-02',
        'focus_minutes': 100,
        'solves': 1,
        'tasks_done': 4,
        'points': 150,
        'rating': 860,
        'is_work_day': 1,
        'froze': 0,
        'computed_at': '2026-04-02T20:00:00.000Z',
      });
      pushedDays.clear();
      await service.syncAll();
      expect(pushedDays, ['2026-04-01', '2026-04-02']);
      expect(
        await localDb.getSetting('sync.cursor.push.daily_stats'),
        '2026-04-02T20:00:00.000000Z',
      );
    });

    test('aborts remaining tables immediately on 401 response', () async {
      final adapter = _StubAdapter((options) async {
        if (options.path == '/rest/v1/focus_sessions') {
          return _jsonResponse({'message': 'JWT expired'}, statusCode: 401);
        }
        return _jsonResponse([]);
      });

      final service = CompanionTableSyncService(
        dio: createDio(adapter),
        localDatabase: localDb,
        syncEngine: engine,
        getUserId: () async => 'user-401',
      );

      final outcomes = await service.syncAll();

      expect(outcomes, hasLength(1));
      expect(outcomes.first.table, LocalDatabase.focusSessionsTable);
      expect(outcomes.first.hasError, isTrue);
      // No subsequent table was requested
      expect(
        adapter.requests.every((r) => r.path == '/rest/v1/focus_sessions'),
        isTrue,
      );
    });

    test(
      'isolates single-table timeout failure without blocking other tables',
      () async {
        final adapter = _StubAdapter((options) async {
          if (options.path == '/rest/v1/unlocks') {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.connectionTimeout,
            );
          }
          if (options.method == 'GET' &&
              options.path == '/rest/v1/daily_plan') {
            return _jsonResponse([
              {
                'user_id': 'user-iso',
                'id': 'dp-1',
                'day': '2026-04-01',
                'slot_index': 0,
                'task_id': null,
                'title': 'Deep work',
                'problem_key': null,
                'source': 'auto',
                'carried_from': null,
                'is_done': 0,
                'is_deleted': 0,
                'updated_at': '2026-04-01T07:00:00.000Z',
              },
            ]);
          }
          return _jsonResponse([]);
        });

        final service = CompanionTableSyncService(
          dio: createDio(adapter),
          localDatabase: localDb,
          syncEngine: engine,
          getUserId: () async => 'user-iso',
        );

        final outcomes = await service.syncAll();
        expect(outcomes, hasLength(8));

        final unlocks = outcomes.firstWhere(
          (o) => o.table == LocalDatabase.unlocksTable,
        );
        expect(unlocks.error, 'timeout');

        final dailyPlan = outcomes.firstWhere(
          (o) => o.table == LocalDatabase.dailyPlanTable,
        );
        expect(dailyPlan.pulled, 1);
        expect(dailyPlan.hasError, isFalse);
      },
    );

    test('includes Codeforces tables only when enabled', () async {
      final db = await localDb.database;
      await db.insert(LocalDatabase.cfProblemsTable, {
        'problem_key': '1000A',
        'name': 'Codehorses T-shirts',
        'rating': 800,
        'tags': '["implementation"]',
        'updated_at': '2026-04-01T10:00:00.000Z',
      });
      await db.insert(LocalDatabase.cfSubmissionsTable, {
        'id': 9001,
        'problem_key': '1000A',
        'verdict': 'OK',
        'submitted_at': '2026-04-01T10:05:00.000Z',
        'rating': 800,
        'tags': '["implementation"]',
        'updated_at': '2026-04-01T10:05:00.000Z',
      });

      final adapter = _StubAdapter((options) async {
        if (options.method == 'POST') {
          return _emptyResponse(statusCode: 201);
        }
        return _jsonResponse([]);
      });

      final disabledService = CompanionTableSyncService(
        dio: createDio(adapter),
        localDatabase: localDb,
        syncEngine: engine,
        getUserId: () async => 'user-cf',
        isCodeforcesEnabled: () async => false,
      );

      final disabledOutcomes = await disabledService.syncAll();
      expect(
        disabledOutcomes.any((o) => o.table == LocalDatabase.cfProblemsTable),
        isFalse,
      );

      final enabledService = CompanionTableSyncService(
        dio: createDio(adapter),
        localDatabase: localDb,
        syncEngine: engine,
        getUserId: () async => 'user-cf',
        isCodeforcesEnabled: () async => true,
      );

      final enabledOutcomes = await enabledService.syncAll();
      expect(
        enabledOutcomes
            .firstWhere((o) => o.table == LocalDatabase.cfProblemsTable)
            .pushed,
        1,
      );
      expect(
        enabledOutcomes
            .firstWhere((o) => o.table == LocalDatabase.cfSubmissionsTable)
            .pushed,
        1,
      );

      final cfProblemPost = adapter.requests.firstWhere(
        (r) => r.method == 'POST' && r.path == '/rest/v1/cf_problems',
      );
      expect(
        cfProblemPost.queryParameters['on_conflict'],
        'user_id,problem_key',
      );
      final cfSubPost = adapter.requests.firstWhere(
        (r) => r.method == 'POST' && r.path == '/rest/v1/cf_submissions',
      );
      expect(cfSubPost.queryParameters['on_conflict'], 'user_id,id');
    });

    test('saves and loads FullSyncSummary in app_settings', () async {
      final service = CompanionTableSyncService(
        dio: createDio(_StubAdapter((_) async => _jsonResponse([]))),
        localDatabase: localDb,
        syncEngine: engine,
        getUserId: () async => 'user-sum',
      );

      final summary = FullSyncSummary(
        completedAt: DateTime.utc(2026, 4, 2, 12, 30),
        outcomes: const [
          TableSyncOutcome(table: 'tasks', label: 'tasks', pushed: 3),
          TableSyncOutcome(
            table: 'focus_sessions',
            label: 'focus blocks',
            pulled: 2,
          ),
        ],
      );

      await service.saveSummary(summary);
      final loaded = await service.loadLastSummary();

      expect(loaded, isNotNull);
      expect(loaded!.completedAt, summary.completedAt);
      expect(loaded.toPlainWords(), 'Synced 3 tasks and 2 focus blocks');
    });

    test(
      'pulls all 3 same-millisecond daily_plan slots and advances composite cursor',
      () async {
        const userId = 'user-plan';
        const sameTs = '2026-04-05T08:00:00.123000Z';
        final adapter = _StubAdapter((options) async {
          if (options.method == 'GET' &&
              options.path == '/rest/v1/daily_plan') {
            return _jsonResponse([
              for (final slot in [0, 1, 2])
                {
                  'user_id': userId,
                  'id': 'dp-slot-$slot',
                  'day': '2026-04-05',
                  'slot_index': slot,
                  'task_id': null,
                  'title': 'Slot $slot',
                  'problem_key': null,
                  'source': 'manual',
                  'carried_from': null,
                  'is_done': 0,
                  'is_deleted': 0,
                  'updated_at': sameTs,
                },
            ]);
          }
          return _jsonResponse([]);
        });

        final service = CompanionTableSyncService(
          dio: createDio(adapter),
          localDatabase: localDb,
          syncEngine: engine,
          getUserId: () async => userId,
        );

        final outcomes = await service.syncAll();
        final planOutcome = outcomes.firstWhere(
          (o) => o.table == LocalDatabase.dailyPlanTable,
        );
        expect(planOutcome.pulled, 3);

        final db = await localDb.database;
        final rows = await db.query(
          LocalDatabase.dailyPlanTable,
          orderBy: 'slot_index ASC',
        );
        expect(rows.map((r) => r['id']).toList(), [
          'dp-slot-0',
          'dp-slot-1',
          'dp-slot-2',
        ]);
        expect(
          await localDb.getSetting('sync.cursor.pull.daily_plan'),
          '$sameTs|dp-slot-2',
        );

        final getReq = adapter.requests.firstWhere(
          (r) => r.method == 'GET' && r.path == '/rest/v1/daily_plan',
        );
        expect(getReq.queryParameters['order'], 'updated_at.asc,id.asc');
      },
    );

    test(
      'legacy timestamp-only pull cursor falls back to gte. and catches siblings',
      () async {
        const userId = 'user-legacy';
        const legacyTs = '2026-04-05T08:00:00.123000Z';
        await localDb.setSetting('sync.cursor.pull.daily_plan', legacyTs);

        final adapter = _StubAdapter((options) async {
          if (options.method == 'GET' &&
              options.path == '/rest/v1/daily_plan') {
            return _jsonResponse([
              {
                'user_id': userId,
                'id': 'dp-slot-1',
                'day': '2026-04-05',
                'slot_index': 1,
                'task_id': null,
                'title': 'Sibling 1',
                'problem_key': null,
                'source': 'manual',
                'carried_from': null,
                'is_done': 0,
                'is_deleted': 0,
                'updated_at': legacyTs,
              },
              {
                'user_id': userId,
                'id': 'dp-slot-2',
                'day': '2026-04-05',
                'slot_index': 2,
                'task_id': null,
                'title': 'Sibling 2',
                'problem_key': null,
                'source': 'manual',
                'carried_from': null,
                'is_done': 0,
                'is_deleted': 0,
                'updated_at': legacyTs,
              },
            ]);
          }
          return _jsonResponse([]);
        });

        final service = CompanionTableSyncService(
          dio: createDio(adapter),
          localDatabase: localDb,
          syncEngine: engine,
          getUserId: () async => userId,
        );

        final outcomes = await service.syncAll();
        expect(
          outcomes
              .firstWhere((o) => o.table == LocalDatabase.dailyPlanTable)
              .pulled,
          2,
        );

        final getReq = adapter.requests.firstWhere(
          (r) => r.method == 'GET' && r.path == '/rest/v1/daily_plan',
        );
        expect(getReq.queryParameters['updated_at'], 'gte.$legacyTs');
        expect(getReq.queryParameters.containsKey('or'), isFalse);
        expect(
          await localDb.getSetting('sync.cursor.pull.daily_plan'),
          '$legacyTs|dp-slot-2',
        );
      },
    );

    test('onTablesUpdated emits pulled table names', () async {
      final emitted = <Set<String>>[];
      final adapter = _StubAdapter((options) async {
        if (options.method == 'GET' && options.path == '/rest/v1/unlocks') {
          return _jsonResponse([
            {
              'user_id': 'user-stream',
              'id': 'unlock-1',
              'kind': 'streak_freeze',
              'cost_points': 50,
              'unlocked_at': '2026-04-05T12:00:00.000Z',
              'expires_at': null,
              'updated_at': '2026-04-05T12:00:00.000Z',
            },
          ]);
        }
        return _jsonResponse([]);
      });

      final service = CompanionTableSyncService(
        dio: createDio(adapter),
        localDatabase: localDb,
        syncEngine: engine,
        getUserId: () async => 'user-stream',
      );
      final sub = service.onTablesUpdated.listen(emitted.add);
      addTearDown(sub.cancel);

      await service.syncAll();
      await Future<void>.delayed(Duration.zero);

      expect(emitted, [
        {LocalDatabase.unlocksTable},
      ]);
    });

    test(
      'concurrent syncAll calls coalesce into at most 1 trailing pass',
      () async {
        final firstRequestStarted = Completer<void>();
        final releaseFirstPass = Completer<void>();
        var focusGetCount = 0;

        final adapter = _StubAdapter((options) async {
          if (options.method == 'GET' &&
              options.path == '/rest/v1/focus_sessions') {
            focusGetCount++;
            if (focusGetCount == 1) {
              firstRequestStarted.complete();
              await releaseFirstPass.future;
            }
          }
          return _jsonResponse([]);
        });

        final service = CompanionTableSyncService(
          dio: createDio(adapter),
          localDatabase: localDb,
          syncEngine: engine,
          getUserId: () async => 'user-coalesce',
        );

        final f1 = service.syncAll();
        await firstRequestStarted.future;
        final f2 = service.syncAll();
        final f3 = service.syncAll();

        releaseFirstPass.complete();
        await Future.wait([f1, f2, f3]);

        // Initial pass + exactly 1 trailing pass = 2
        expect(focusGetCount, 2);
      },
    );

    test(
      'normalizes Postgres +00:00 timestamps to canonical UTC Z on pull and upsert',
      () async {
        const pgTimestamp = '2026-04-05T10:15:30.500+00:00';
        const canonicalUtc = '2026-04-05T10:15:30.500000Z';
        expect(SyncedRowEngine.normalizeIsoUtc(pgTimestamp), canonicalUtc);

        final adapter = _StubAdapter((options) async {
          if (options.method == 'GET' && options.path == '/rest/v1/unlocks') {
            return _jsonResponse([
              {
                'user_id': 'user-tz',
                'id': 'unlock-tz',
                'kind': 'reward',
                'cost_points': 10,
                'unlocked_at': pgTimestamp,
                'expires_at': null,
                'updated_at': pgTimestamp,
              },
            ]);
          }
          return _jsonResponse([]);
        });

        final service = CompanionTableSyncService(
          dio: createDio(adapter),
          localDatabase: localDb,
          syncEngine: engine,
          getUserId: () async => 'user-tz',
        );

        await service.syncAll();

        final db = await localDb.database;
        final rows = await db.query(
          LocalDatabase.unlocksTable,
          where: 'id = ?',
          whereArgs: ['unlock-tz'],
        );
        expect(rows, hasLength(1));
        expect(rows.first['updated_at'], canonicalUtc);
        expect(
          await localDb.getSetting('sync.cursor.pull.unlocks'),
          '$canonicalUtc|unlock-tz',
        );
      },
    );
  });

  group('FullSyncSummary.toPlainWords', () {
    final now = DateTime.utc(2026, 4, 2, 12);

    test('reports Everything up to date when no changes or errors', () {
      final summary = FullSyncSummary(
        completedAt: now,
        outcomes: const [
          TableSyncOutcome(table: 'tasks', label: 'tasks'),
          TableSyncOutcome(table: 'focus_sessions', label: 'focus blocks'),
        ],
      );
      expect(summary.toPlainWords(), 'Everything up to date');
    });

    test('formats counted changes across multiple tables', () {
      final summary = FullSyncSummary(
        completedAt: now,
        outcomes: const [
          TableSyncOutcome(table: 'tasks', label: 'tasks', pushed: 2, pulled: 1),
          TableSyncOutcome(
            table: 'focus_sessions',
            label: 'focus blocks',
            pulled: 2,
          ),
        ],
      );
      expect(summary.toPlainWords(), 'Synced 3 tasks and 2 focus blocks');
    });

    test('aggregates cf_problems and cf_submissions under Codeforces data', () {
      final summary = FullSyncSummary(
        completedAt: now,
        outcomes: const [
          TableSyncOutcome(
            table: 'cf_problems',
            label: 'Codeforces data',
            pushed: 2,
          ),
          TableSyncOutcome(
            table: 'cf_submissions',
            label: 'Codeforces data',
            pulled: 5,
          ),
        ],
      );
      expect(summary.toPlainWords(), 'Synced 7 Codeforces data');
    });

    test('formats partial failure concisely', () {
      final summary = FullSyncSummary(
        completedAt: now,
        outcomes: const [
          TableSyncOutcome(table: 'tasks', label: 'tasks', pushed: 3),
          TableSyncOutcome(
            table: 'unlocks',
            label: 'unlocks',
            error: 'timeout',
          ),
        ],
      );
      expect(
        summary.toPlainWords(),
        'Synced tasks; unlocks failed (timeout)',
      );
    });
  });

  group('SyncedRowEngine additions', () {
    test('getRowsSince returns rows at or after cursor ordered by version then pk', () async {
      await engine.upsertBatch(SyncedTable.streakFreezes, [
        {
          'week_key': '2026-W01',
          'used_on_day': '2026-01-03',
          'created_at': '2026-01-03T10:00:00.000Z',
        },
        {
          'week_key': '2026-W02',
          'used_on_day': '2026-01-10',
          'created_at': '2026-01-10T10:00:00.000Z',
        },
        {
          'week_key': '2026-W03',
          'used_on_day': '2026-01-17',
          'created_at': '2026-01-17T10:00:00.000Z',
        },
      ]);

      final rows = await engine.getRowsSince(
        SyncedTable.streakFreezes,
        '2026-01-03T10:00:00.000Z',
      );
      expect(
        rows.map((r) => r['week_key']).toList(),
        ['2026-W01', '2026-W02', '2026-W03'],
      );
    });

    test('upsertBatchInTransaction enforces LWW inside transaction', () async {
      final db = await localDb.database;
      await engine.upsertRow(SyncedTable.cfProblems, {
        'problem_key': '1A',
        'name': 'Theatre Square',
        'rating': 1000,
        'tags': '["math"]',
        'updated_at': '2026-04-02T10:00:00.000Z',
      });

      final applied = await db.transaction(
        (txn) => engine.upsertBatchInTransaction(
          txn,
          SyncedTable.cfProblems,
          [
            {
              'problem_key': '1A',
              'name': 'Stale Name',
              'rating': 900,
              'tags': '[]',
              'updated_at': '2026-04-01T10:00:00.000Z',
            },
            {
              'problem_key': '2A',
              'name': 'Winner',
              'rating': 1500,
              'tags': '["implementation"]',
              'updated_at': '2026-04-02T11:00:00.000Z',
            },
          ],
        ),
      );

      expect(applied, 1);
      final rows = await db.query(LocalDatabase.cfProblemsTable);
      expect(rows, hasLength(2));
      final p1 = rows.firstWhere((r) => r['problem_key'] == '1A');
      expect(p1['name'], 'Theatre Square');
    });
  });
}
