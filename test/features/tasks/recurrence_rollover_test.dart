import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:syncpulse/core/services/notification_service.dart';
import 'package:syncpulse/core/sync/sync_service.dart';
import 'package:syncpulse/features/tasks/data/datasources/task_local_datasource.dart';
import 'package:syncpulse/features/tasks/data/models/task_model.dart';
import 'package:syncpulse/features/tasks/data/repositories/task_repository_impl.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';
import 'package:syncpulse/features/tasks/presentation/cubit/tasks_cubit.dart';
import 'package:syncpulse/features/tasks/presentation/cubit/tasks_state.dart';

class _InMemoryTaskLocalDataSource implements TaskLocalDataSource {
  final Map<String, TaskModel> _store = {};

  @override
  Future<List<TaskModel>> getActiveTasks() async =>
      _store.values.where((t) => !t.isDeleted).toList();

  @override
  Future<TaskModel?> getTaskById(String id) async => _store[id];

  @override
  Future<void> upsertTask(TaskModel task) async {
    _store[task.id] = task;
  }

  @override
  Future<void> upsertTasks(List<TaskModel> tasks) async {
    for (final task in tasks) {
      _store[task.id] = task;
    }
  }

  @override
  Future<void> markSoftDeleted(String id, DateTime updatedAt) async {
    final existing = _store[id];
    if (existing != null) {
      _store[id] = existing.copyWith(isDeleted: true, updatedAt: updatedAt);
    }
  }

  @override
  Future<List<TaskModel>> getPendingSyncTasks() async =>
      _store.values.where((t) => !t.isSynced).toList();

  @override
  Future<void> markAsSynced(String id) async {}

  @override
  Future<void> markAsSyncedBatch(Map<String, DateTime> taskVersions) async {}

  @override
  Future<void> hardDeleteTask(String id) async {
    _store.remove(id);
  }

  @override
  Future<void> hardDeleteTasks(Map<String, DateTime> taskVersions) async {}

  @override
  Future<DateTime?> getLastSyncAt() async => null;

  @override
  Future<void> setLastSyncAt(DateTime at) async {}

  @override
  Future<List<String>> getSyncedActiveTaskIds() async => const [];

  @override
  Future<Map<String, DateTime>> getSyncedActiveTaskVersions(
    List<String> ids,
  ) async => const {};

  @override
  Future<void> reconcileRemoteTasks(List<TaskModel> remoteTasks) async {}
}

class _MockSyncService extends Mock implements SyncService {}

class _MockNotificationService extends Mock implements NotificationService {}

void main() {
  late _InMemoryTaskLocalDataSource dataSource;
  late TaskRepositoryImpl repository;
  late _MockSyncService syncService;
  late _MockNotificationService notificationService;
  late StreamController<SyncCompletionEvent> syncController;
  late TasksCubit cubit;

  setUpAll(() {
    registerFallbackValue(
      TaskEntity(
        id: 'fallback',
        title: 'Fallback',
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
    );
  });

  setUp(() {
    dataSource = _InMemoryTaskLocalDataSource();
    repository = TaskRepositoryImpl(localDataSource: dataSource);
    syncService = _MockSyncService();
    notificationService = _MockNotificationService();
    syncController = StreamController<SyncCompletionEvent>.broadcast();

    when(
      () => syncService.onSyncCompleted,
    ).thenAnswer((_) => syncController.stream);
    when(() => syncService.scheduleSync()).thenAnswer((_) {});
    when(
      () => notificationService.scheduleTaskReminder(any()),
    ).thenAnswer((_) async {});
    when(
      () => notificationService.cancelTaskReminder(any()),
    ).thenAnswer((_) async {});

    cubit = TasksCubit(
      taskRepository: repository,
      syncService: syncService,
      notificationService: notificationService,
    );
  });

  tearDown(() async {
    await cubit.close();
    await syncController.close();
  });

  group('Repeating task rollover', () {
    test(
      'daily rollover preserves exact hour:minute, reminderMinutes, and resets subtasks',
      () async {
        final due = DateTime(2026, 6, 15, 9, 45);
        await cubit.loadTasks();
        await cubit.createTask(
          title: 'Morning standup',
          dueDate: due,
          recurrence: TaskRecurrence.daily,
          reminderMinutes: 15,
          subtasks: const [
            SubTask(id: 's1', title: 'Check PRs', isCompleted: true),
            SubTask(id: 's2', title: 'Write update', isCompleted: true),
          ],
        );

        final created = (cubit.state as TasksLoaded).allTasks.single;
        await cubit.toggleComplete(created.id);

        final loaded = cubit.state as TasksLoaded;
        expect(loaded.allTasks, hasLength(2));

        final completed = loaded.allTasks.singleWhere(
          (t) => t.id == created.id,
        );
        final next = loaded.allTasks.singleWhere((t) => t.id != created.id);

        expect(completed.isCompleted, isTrue);
        expect(next.isCompleted, isFalse);
        expect(next.title, 'Morning standup');
        expect(next.recurrence, TaskRecurrence.daily);
        expect(next.reminderMinutes, 15);

        final nextLocal = next.dueDate!.toLocal();
        expect(nextLocal.year, 2026);
        expect(nextLocal.month, 6);
        expect(nextLocal.day, 16);
        expect(nextLocal.hour, 9);
        expect(nextLocal.minute, 45);

        expect(next.subtasks, hasLength(2));
        expect(next.subtasks.map((s) => s.title), [
          'Check PRs',
          'Write update',
        ]);
        expect(next.subtasks.every((s) => !s.isCompleted), isTrue);

        verify(() => notificationService.cancelTaskReminder(created.id))
            .called(1);
        verify(() => notificationService.scheduleTaskReminder(next)).called(1);
      },
    );

    test('weekly rollover adds 7 days and preserves exact hour:minute', () async {
      final due = DateTime(2026, 6, 15, 14, 20);
      await cubit.loadTasks();
      await cubit.createTask(
        title: 'Weekly review',
        dueDate: due,
        recurrence: TaskRecurrence.weekly,
      );

      final created = (cubit.state as TasksLoaded).allTasks.single;
      await cubit.toggleComplete(created.id);

      final loaded = cubit.state as TasksLoaded;
      final next = loaded.allTasks.singleWhere((t) => t.id != created.id);
      final nextLocal = next.dueDate!.toLocal();

      expect(nextLocal.year, 2026);
      expect(nextLocal.month, 6);
      expect(nextLocal.day, 22);
      expect(nextLocal.hour, 14);
      expect(nextLocal.minute, 20);
    });

    test(
      'monthly rollover preserves exact hour:minute for standard dates',
      () async {
        final due = DateTime(2026, 5, 10, 17, 5);
        await cubit.loadTasks();
        await cubit.createTask(
          title: 'Monthly invoice',
          dueDate: due,
          recurrence: TaskRecurrence.monthly,
        );

        final created = (cubit.state as TasksLoaded).allTasks.single;
        await cubit.toggleComplete(created.id);

        final loaded = cubit.state as TasksLoaded;
        final next = loaded.allTasks.singleWhere((t) => t.id != created.id);
        final nextLocal = next.dueDate!.toLocal();

        expect(nextLocal.year, 2026);
        expect(nextLocal.month, 6);
        expect(nextLocal.day, 10);
        expect(nextLocal.hour, 17);
        expect(nextLocal.minute, 5);
      },
    );

    test(
      'Jan 31 monthly rollover clamps to Feb 28 in non-leap year',
      () async {
        final due = DateTime(2027, 1, 31, 8, 30);
        await cubit.loadTasks();
        await cubit.createTask(
          title: 'End of month report',
          dueDate: due,
          recurrence: TaskRecurrence.monthly,
        );

        final created = (cubit.state as TasksLoaded).allTasks.single;
        await cubit.toggleComplete(created.id);

        final loaded = cubit.state as TasksLoaded;
        final next = loaded.allTasks.singleWhere((t) => t.id != created.id);
        final nextLocal = next.dueDate!.toLocal();

        expect(nextLocal.year, 2027);
        expect(nextLocal.month, 2);
        expect(nextLocal.day, 28);
        expect(nextLocal.hour, 8);
        expect(nextLocal.minute, 30);
      },
    );

    test('Jan 31 monthly rollover clamps to Feb 29 in leap year', () async {
      final due = DateTime(2028, 1, 31, 21, 15);
      await cubit.loadTasks();
      await cubit.createTask(
        title: 'Leap year report',
        dueDate: due,
        recurrence: TaskRecurrence.monthly,
      );

      final created = (cubit.state as TasksLoaded).allTasks.single;
      await cubit.toggleComplete(created.id);

      final loaded = cubit.state as TasksLoaded;
      final next = loaded.allTasks.singleWhere((t) => t.id != created.id);
      final nextLocal = next.dueDate!.toLocal();

      expect(nextLocal.year, 2028);
      expect(nextLocal.month, 2);
      expect(nextLocal.day, 29);
      expect(nextLocal.hour, 21);
      expect(nextLocal.minute, 15);
    });
  });

  group('rescheduleTask', () {
    test('updates dueDate and preserves reminderMinutes', () async {
      final originalDue = DateTime(2026, 6, 15, 10, 0);
      final newDue = DateTime(2026, 6, 20, 16, 30);
      await cubit.loadTasks();
      await cubit.createTask(
        title: 'Reschedule me',
        dueDate: originalDue,
        reminderMinutes: 30,
      );

      final created = (cubit.state as TasksLoaded).allTasks.single;
      final ok = await cubit.rescheduleTask(created.id, newDue);

      expect(ok, isTrue);
      final updated = (cubit.state as TasksLoaded).allTasks.single;
      expect(updated.dueDate!.toLocal(), newDue);
      expect(updated.reminderMinutes, 30);

      final persisted = await repository.getTaskById(created.id);
      expect(persisted.task!.dueDate!.toLocal(), newDue);
      expect(persisted.task!.reminderMinutes, 30);
    });

    test('clears dueDate and reminderMinutes when null', () async {
      final originalDue = DateTime(2026, 6, 15, 10, 0);
      await cubit.loadTasks();
      await cubit.createTask(
        title: 'Clear my date',
        dueDate: originalDue,
        reminderMinutes: 10,
      );

      final created = (cubit.state as TasksLoaded).allTasks.single;
      final ok = await cubit.rescheduleTask(created.id, null);

      expect(ok, isTrue);
      final updated = (cubit.state as TasksLoaded).allTasks.single;
      expect(updated.dueDate, isNull);
      expect(updated.reminderMinutes, isNull);

      final persisted = await repository.getTaskById(created.id);
      expect(persisted.task!.dueDate, isNull);
      expect(persisted.task!.reminderMinutes, isNull);
    });

    test('returns false when task does not exist', () async {
      await cubit.loadTasks();
      final ok = await cubit.rescheduleTask(
        'missing-id',
        DateTime(2026, 6, 20, 12, 0),
      );
      expect(ok, isFalse);
    });
  });
}
