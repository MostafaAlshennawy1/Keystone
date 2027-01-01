import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/features/tasks/data/datasources/task_local_datasource.dart';
import 'package:syncpulse/features/tasks/data/models/task_model.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';

void main() {
  late LocalDatabase localDb;
  late TaskLocalDataSourceImpl dataSource;

  TaskModel makeTask({
    required String id,
    String title = 'Task',
    String? description,
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueDate,
    bool isCompleted = false,
    bool isSynced = false,
    bool isDeleted = false,
    DateTime? updatedAt,
  }) {
    return TaskModel(
      id: id,
      title: title,
      description: description,
      priority: priority,
      dueDate: dueDate,
      isCompleted: isCompleted,
      isSynced: isSynced,
      isDeleted: isDeleted,
      updatedAt: updatedAt ?? DateTime.utc(2026, 1, 10, 12, 0, 0),
    );
  }

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    localDb = LocalDatabase(
      databaseFactoryOverride: databaseFactoryFfi,
      databasePathOverride: inMemoryDatabasePath,
    );
    dataSource = TaskLocalDataSourceImpl(localDb);
    final db = await localDb.database;
    await db.delete(LocalDatabase.tasksTable);
  });

  tearDown(() async {
    await localDb.close();
  });

  group('TaskLocalDataSourceImpl', () {
    test(
      'upsertTask inserts/updates and getActiveTasks excludes soft-deleted',
      () async {
        final activeLow = makeTask(
          id: 'active-1',
          title: 'Active 1',
          priority: TaskPriority.low,
          isDeleted: false,
        );
        final activeHigh = makeTask(
          id: 'active-2',
          title: 'Active 2',
          priority: TaskPriority.high,
          isDeleted: false,
        );
        final deleted = makeTask(
          id: 'deleted-1',
          title: 'Deleted',
          isDeleted: true,
        );

        await dataSource.upsertTask(activeLow);
        await dataSource.upsertTask(activeHigh);
        await dataSource.upsertTask(deleted);

        final activeTasks = await dataSource.getActiveTasks();

        expect(activeTasks.map((t) => t.id), ['active-2', 'active-1']);
        expect(activeTasks.any((t) => t.id == 'deleted-1'), isFalse);

        // Verify upsert replaces existing row cleanly.
        await dataSource.upsertTask(
          activeLow.copyWith(title: 'Updated Active 1'),
        );
        final updated = await dataSource.getTaskById('active-1');
        expect(updated?.title, 'Updated Active 1');
      },
    );

    test('markSoftDeleted sets is_deleted = 1 and is_synced = 0', () async {
      final task = makeTask(
        id: 'task-soft-del',
        isSynced: true,
        isDeleted: false,
        updatedAt: DateTime.utc(2026, 1, 1),
      );
      await dataSource.upsertTask(task);

      final deleteTime = DateTime.utc(2026, 1, 2, 8, 30);
      await dataSource.markSoftDeleted('task-soft-del', deleteTime);

      final db = await localDb.database;
      final rows = await db.query(
        LocalDatabase.tasksTable,
        where: 'id = ?',
        whereArgs: ['task-soft-del'],
      );

      expect(rows, hasLength(1));
      expect(rows.first['is_deleted'], 1);
      expect(rows.first['is_synced'], 0);
      expect(rows.first['updated_at'], TaskModel.normalizeUtcIso(deleteTime));

      expect(await dataSource.getActiveTasks(), isEmpty);
    });

    test('getPendingSyncTasks returns only rows where is_synced = 0', () async {
      final pendingActive = makeTask(
        id: 'pending-active',
        isSynced: false,
        isDeleted: false,
        updatedAt: DateTime.utc(2026, 1, 1, 10),
      );
      final pendingDeleted = makeTask(
        id: 'pending-deleted',
        isSynced: false,
        isDeleted: true,
        updatedAt: DateTime.utc(2026, 1, 1, 11),
      );
      final synced = makeTask(
        id: 'synced-active',
        isSynced: true,
        isDeleted: false,
        updatedAt: DateTime.utc(2026, 1, 1, 12),
      );

      await dataSource.upsertTask(pendingActive);
      await dataSource.upsertTask(pendingDeleted);
      await dataSource.upsertTask(synced);

      final pending = await dataSource.getPendingSyncTasks();

      expect(pending.map((t) => t.id), ['pending-active', 'pending-deleted']);
    });

    test('batch writes and sync watermark round-trip', () async {
      await dataSource.upsertTasks([
        makeTask(id: 'batch-1'),
        makeTask(id: 'batch-2'),
        makeTask(id: 'batch-3'),
      ]);

      await dataSource.markAsSyncedBatch({
        'batch-1': DateTime.utc(2026, 1, 10, 12, 0, 0),
        'batch-2': DateTime.utc(2026, 1, 10, 12, 0, 0),
      });
      expect((await dataSource.getTaskById('batch-1'))?.isSynced, isTrue);
      expect((await dataSource.getTaskById('batch-2'))?.isSynced, isTrue);
      expect((await dataSource.getTaskById('batch-3'))?.isSynced, isFalse);

      await dataSource.markSoftDeleted(
        'batch-3',
        DateTime.utc(2026, 1, 10, 12, 0, 0),
      );
      await dataSource.hardDeleteTasks({
        'batch-3': DateTime.utc(2026, 1, 10, 12, 0, 0),
      });
      expect(await dataSource.getTaskById('batch-3'), isNull);

      expect(await dataSource.getLastSyncAt(), isNull);
      final watermark = DateTime.utc(2026, 1, 15, 10, 30);
      await dataSource.setLastSyncAt(watermark);
      expect(await dataSource.getLastSyncAt(), watermark);
    });

    group('reconcileRemoteTasks', () {
      test('inserts new remote tasks not present locally', () async {
        final remoteNew = makeTask(
          id: 'remote-new',
          title: 'From Server',
          isSynced: true,
          updatedAt: DateTime.utc(2026, 1, 15),
        );

        await dataSource.reconcileRemoteTasks([remoteNew]);

        final fetched = await dataSource.getTaskById('remote-new');
        expect(fetched, isNotNull);
        expect(fetched!.title, 'From Server');
        expect(fetched.isSynced, isTrue);
      });

      test(
        'overwrites local synced task when remote updatedAt is newer',
        () async {
          final localSynced = makeTask(
            id: 'synced-1',
            title: 'Old Local Title',
            isSynced: true,
            updatedAt: DateTime.utc(2026, 1, 10, 12, 0),
          );
          await dataSource.upsertTask(localSynced);

          final newerRemote = makeTask(
            id: 'synced-1',
            title: 'New Remote Title',
            isCompleted: true,
            isSynced: true,
            updatedAt: DateTime.utc(2026, 1, 10, 12, 5),
          );

          await dataSource.reconcileRemoteTasks([newerRemote]);

          final fetched = await dataSource.getTaskById('synced-1');
          expect(fetched?.title, 'New Remote Title');
          expect(fetched?.isCompleted, isTrue);
          expect(fetched?.updatedAt, newerRemote.updatedAt);
        },
      );

      test(
        'does NOT overwrite local synced task when remote updatedAt is older or equal',
        () async {
          final localSynced = makeTask(
            id: 'synced-2',
            title: 'Current Local Title',
            isSynced: true,
            updatedAt: DateTime.utc(2026, 1, 10, 12, 0),
          );
          await dataSource.upsertTask(localSynced);

          final olderRemote = makeTask(
            id: 'synced-2',
            title: 'Stale Remote Title',
            isSynced: true,
            updatedAt: DateTime.utc(2026, 1, 10, 11, 59),
          );

          await dataSource.reconcileRemoteTasks([olderRemote]);

          final fetched = await dataSource.getTaskById('synced-2');
          expect(fetched?.title, 'Current Local Title');
          expect(fetched?.updatedAt, localSynced.updatedAt);
        },
      );

      test(
        'accepts strictly newer remote edit over local unsynced non-deleted task (Item 3 LWW unblock)',
        () async {
          final localUnsynced = makeTask(
            id: 'unsynced-1',
            title: 'Offline User Edit',
            isCompleted: true,
            isSynced: false,
            updatedAt: DateTime.utc(2026, 1, 10, 10, 0),
          );
          await dataSource.upsertTask(localUnsynced);

          final muchNewerRemote = makeTask(
            id: 'unsynced-1',
            title: 'Remote Overwrite Attempt',
            isCompleted: false,
            isSynced: true,
            updatedAt: DateTime.utc(2026, 1, 11, 23, 59),
          );

          await dataSource.reconcileRemoteTasks([muchNewerRemote]);

          final fetched = await dataSource.getTaskById('unsynced-1');
          expect(fetched, isNotNull);
          expect(fetched!.title, 'Remote Overwrite Attempt');
          expect(fetched.isSynced, isTrue);
          expect(fetched.updatedAt, muchNewerRemote.updatedAt);

          // Older remote edit must NEVER overwrite a newer local unsynced edit.
          final olderLocal = makeTask(
            id: 'unsynced-2',
            title: 'Newer Offline Edit',
            isSynced: false,
            updatedAt: DateTime.utc(2026, 1, 10, 14, 0),
          );
          await dataSource.upsertTask(olderLocal);
          await dataSource.reconcileRemoteTasks([
            makeTask(
              id: 'unsynced-2',
              title: 'Stale Remote Edit',
              isSynced: true,
              updatedAt: DateTime.utc(2026, 1, 10, 13, 0),
            ),
          ]);
          final kept = await dataSource.getTaskById('unsynced-2');
          expect(kept!.title, 'Newer Offline Edit');
          expect(kept.isSynced, isFalse);
        },
      );
    });
  });
}
