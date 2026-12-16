import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:syncpulse/core/errors/failures.dart';
import 'package:syncpulse/core/sync/sync_service.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';
import 'package:syncpulse/features/tasks/domain/repositories/task_repository.dart';
import 'package:syncpulse/features/tasks/presentation/cubit/tasks_cubit.dart';
import 'package:syncpulse/features/tasks/presentation/cubit/tasks_state.dart';

class MockTaskRepository extends Mock implements TaskRepository {}

class MockSyncService extends Mock implements SyncService {}

void main() {
  late MockTaskRepository mockTaskRepository;
  late MockSyncService mockSyncService;
  late StreamController<void> syncCompletedController;

  final now = DateTime.utc(2026, 5, 1, 10, 0);

  final tLowActiveTask = TaskEntity(
    id: 'task-1',
    title: 'Low priority task',
    description: 'Details 1',
    priority: TaskPriority.low,
    isCompleted: false,
    isSynced: true,
    isDeleted: false,
    updatedAt: now,
  );

  final tHighActiveTask = TaskEntity(
    id: 'task-2',
    title: 'High priority task',
    description: 'Details 2',
    priority: TaskPriority.high,
    dueDate: DateTime.utc(2026, 5, 10),
    isCompleted: false,
    isSynced: false,
    isDeleted: false,
    updatedAt: now,
  );

  final tCompletedTask = TaskEntity(
    id: 'task-3',
    title: 'Completed task',
    priority: TaskPriority.medium,
    isCompleted: true,
    isSynced: true,
    isDeleted: false,
    updatedAt: now,
  );

  final tAllTasks = [tLowActiveTask, tHighActiveTask, tCompletedTask];

  setUpAll(() {
    registerFallbackValue(TaskPriority.low);
    registerFallbackValue(tLowActiveTask);
  });

  setUp(() {
    mockTaskRepository = MockTaskRepository();
    mockSyncService = MockSyncService();
    syncCompletedController = StreamController<void>.broadcast();

    when(() => mockSyncService.onSyncCompleted)
        .thenAnswer((_) => syncCompletedController.stream);
    when(() => mockSyncService.syncAll())
        .thenAnswer((_) async => const SyncResult());
  });

  tearDown(() async {
    await syncCompletedController.close();
  });

  TasksCubit buildCubit() => TasksCubit(
        taskRepository: mockTaskRepository,
        syncService: mockSyncService,
      );

  group('TasksCubit', () {
    test('initial state is TasksInitial', () {
      final cubit = buildCubit();
      expect(cubit.state, const TasksInitial());
      cubit.close();
    });

    group('loadTasks', () {
      blocTest<TasksCubit, TasksState>(
        'emits [TasksLoading, TasksLoaded] when getTasks succeeds',
        setUp: () {
          when(() => mockTaskRepository.getTasks())
              .thenAnswer((_) async => (failure: null, tasks: tAllTasks));
        },
        build: buildCubit,
        act: (cubit) => cubit.loadTasks(),
        expect: () => [
          const TasksLoading(),
          TasksLoaded(allTasks: tAllTasks),
        ],
        verify: (_) {
          verify(() => mockTaskRepository.getTasks()).called(1);
        },
      );

      blocTest<TasksCubit, TasksState>(
        'emits [TasksLoading, TasksError] when getTasks fails',
        setUp: () {
          when(() => mockTaskRepository.getTasks()).thenAnswer(
            (_) async => (
              failure: const CacheFailure(message: 'Database read failed'),
              tasks: null,
            ),
          );
        },
        build: buildCubit,
        act: (cubit) => cubit.loadTasks(),
        expect: () => const [
          TasksLoading(),
          TasksError(message: 'Database read failed'),
        ],
        verify: (_) {
          verify(() => mockTaskRepository.getTasks()).called(1);
        },
      );
    });

    group('setFilter', () {
      blocTest<TasksCubit, TasksState>(
        'updates TasksLoaded.filteredTasks for highPriority and completed filters',
        build: buildCubit,
        seed: () => TasksLoaded(allTasks: tAllTasks),
        act: (cubit) {
          cubit.setFilter(TaskFilter.highPriority);
          cubit.setFilter(TaskFilter.completed);
        },
        expect: () => [
          TasksLoaded(
            allTasks: tAllTasks,
            filter: TaskFilter.highPriority,
          ),
          TasksLoaded(
            allTasks: tAllTasks,
            filter: TaskFilter.completed,
          ),
        ],
        verify: (cubit) {
          final state = cubit.state as TasksLoaded;
          expect(state.filteredTasks, [tCompletedTask]);

          final highState = TasksLoaded(
            allTasks: tAllTasks,
            filter: TaskFilter.highPriority,
          );
          expect(highState.filteredTasks, [tHighActiveTask]);
        },
      );
    });

    group('mutations', () {
      blocTest<TasksCubit, TasksState>(
        'createTask reloads tasks silently and triggers syncService.syncAll()',
        setUp: () {
          when(
            () => mockTaskRepository.createTask(
              title: any(named: 'title'),
              description: any(named: 'description'),
              priority: any(named: 'priority'),
              dueDate: any(named: 'dueDate'),
            ),
          ).thenAnswer((_) async => (failure: null, task: tHighActiveTask));
          when(() => mockTaskRepository.getTasks()).thenAnswer(
            (_) async => (
              failure: null,
              tasks: [tLowActiveTask, tHighActiveTask],
            ),
          );
        },
        build: buildCubit,
        seed: () => TasksLoaded(allTasks: [tLowActiveTask]),
        act: (cubit) => cubit.createTask(
          title: tHighActiveTask.title,
          description: tHighActiveTask.description,
          priority: tHighActiveTask.priority,
          dueDate: tHighActiveTask.dueDate,
        ),
        expect: () => [
          TasksLoaded(allTasks: [tLowActiveTask, tHighActiveTask]),
        ],
        verify: (_) {
          verify(
            () => mockTaskRepository.createTask(
              title: tHighActiveTask.title,
              description: tHighActiveTask.description,
              priority: tHighActiveTask.priority,
              dueDate: tHighActiveTask.dueDate,
            ),
          ).called(1);
          verify(() => mockTaskRepository.getTasks()).called(1);
          verify(() => mockSyncService.syncAll()).called(1);
        },
      );

      blocTest<TasksCubit, TasksState>(
        'toggleComplete reloads tasks silently and triggers syncService.syncAll()',
        setUp: () {
          final toggledTask = tLowActiveTask.copyWith(
            isCompleted: true,
            isSynced: false,
          );
          when(() => mockTaskRepository.toggleComplete(tLowActiveTask.id))
              .thenAnswer((_) async => (failure: null, task: toggledTask));
          when(() => mockTaskRepository.getTasks())
              .thenAnswer((_) async => (failure: null, tasks: [toggledTask]));
        },
        build: buildCubit,
        seed: () => TasksLoaded(allTasks: [tLowActiveTask]),
        act: (cubit) => cubit.toggleComplete(tLowActiveTask.id),
        expect: () => [
          TasksLoaded(
            allTasks: [
              tLowActiveTask.copyWith(isCompleted: true, isSynced: false),
            ],
          ),
        ],
        verify: (_) {
          verify(() => mockTaskRepository.toggleComplete(tLowActiveTask.id))
              .called(1);
          verify(() => mockTaskRepository.getTasks()).called(1);
          verify(() => mockSyncService.syncAll()).called(1);
        },
      );

      blocTest<TasksCubit, TasksState>(
        'deleteTask reloads tasks silently and triggers syncService.syncAll()',
        setUp: () {
          when(() => mockTaskRepository.deleteTask(tLowActiveTask.id))
              .thenAnswer((_) async => (failure: null));
          when(() => mockTaskRepository.getTasks()).thenAnswer(
            (_) async => (failure: null, tasks: [tHighActiveTask]),
          );
        },
        build: buildCubit,
        seed: () => TasksLoaded(allTasks: [tLowActiveTask, tHighActiveTask]),
        act: (cubit) => cubit.deleteTask(tLowActiveTask.id),
        expect: () => [
          TasksLoaded(allTasks: [tHighActiveTask]),
        ],
        verify: (_) {
          verify(() => mockTaskRepository.deleteTask(tLowActiveTask.id))
              .called(1);
          verify(() => mockTaskRepository.getTasks()).called(1);
          verify(() => mockSyncService.syncAll()).called(1);
        },
      );
    });

    group('onSyncCompleted', () {
      blocTest<TasksCubit, TasksState>(
        'emission triggers silent reload (loadTasks(showLoading: false))',
        setUp: () {
          final syncedTask = tHighActiveTask.copyWith(isSynced: true);
          when(() => mockTaskRepository.getTasks())
              .thenAnswer((_) async => (failure: null, tasks: [syncedTask]));
        },
        build: buildCubit,
        seed: () => TasksLoaded(allTasks: [tHighActiveTask]),
        act: (_) async {
          syncCompletedController.add(null);
          await Future<void>.delayed(Duration.zero);
        },
        expect: () => [
          TasksLoaded(allTasks: [tHighActiveTask.copyWith(isSynced: true)]),
        ],
        verify: (_) {
          verify(() => mockTaskRepository.getTasks()).called(1);
        },
      );
    });
  });
}
