import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:syncpulse/core/errors/exceptions.dart';
import 'package:syncpulse/core/errors/failures.dart';
import 'package:syncpulse/features/tasks/data/datasources/task_local_datasource.dart';
import 'package:syncpulse/features/tasks/data/models/task_model.dart';
import 'package:syncpulse/features/tasks/data/repositories/task_repository_impl.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';

class MockTaskLocalDataSource extends Mock implements TaskLocalDataSource {}

void main() {
  late MockTaskLocalDataSource mockLocalDataSource;
  late TaskRepositoryImpl repository;

  final uuidV4Regex = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  final baseDate = DateTime.utc(2026, 1, 10, 12, 0, 0);

  TaskModel makeModel({
    String id = 'task-1',
    String title = 'Test Task',
    String? description = 'Details',
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueDate,
    bool isCompleted = false,
    bool isSynced = true,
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
      updatedAt: updatedAt ?? baseDate,
    );
  }

  setUpAll(() {
    registerFallbackValue(makeModel());
    registerFallbackValue(baseDate);
    registerFallbackValue(<TaskModel>[]);
  });

  setUp(() {
    mockLocalDataSource = MockTaskLocalDataSource();
    repository = TaskRepositoryImpl(localDataSource: mockLocalDataSource);
  });

  group('TaskRepositoryImpl', () {
    test(
      'createTask generates UUID v4, sets flags & UTC updatedAt, calls upsertTask, and returns task',
      () async {
        when(
          () => mockLocalDataSource.upsertTask(any()),
        ).thenAnswer((_) async {});

        final localDueDate = DateTime(2026, 2, 1, 9, 30);
        final before = DateTime.now().toUtc();

        final result = await repository.createTask(
          title: 'Write unit tests',
          description: 'Phase 6 coverage',
          priority: TaskPriority.high,
          dueDate: localDueDate,
        );

        final after = DateTime.now().toUtc();

        expect(result.failure, isNull);
        expect(result.task, isNotNull);

        final created = result.task!;
        expect(created.id, isNotEmpty);
        expect(uuidV4Regex.hasMatch(created.id), isTrue);
        expect(created.title, 'Write unit tests');
        expect(created.description, 'Phase 6 coverage');
        expect(created.priority, TaskPriority.high);
        expect(created.dueDate, localDueDate.toUtc());
        expect(created.isCompleted, isFalse);
        expect(created.isSynced, isFalse);
        expect(created.isDeleted, isFalse);
        expect(created.updatedAt.isUtc, isTrue);
        expect(
          created.updatedAt.isAfter(
            before.subtract(const Duration(seconds: 1)),
          ),
          isTrue,
        );
        expect(
          created.updatedAt.isBefore(after.add(const Duration(seconds: 1))),
          isTrue,
        );

        final captured =
            verify(
                  () => mockLocalDataSource.upsertTask(captureAny()),
                ).captured.single
                as TaskModel;

        expect(captured.id, created.id);
        expect(captured.isSynced, isFalse);
        expect(captured.isDeleted, isFalse);
        expect(captured.isCompleted, isFalse);
        expect(captured.updatedAt, created.updatedAt);
      },
    );

    test(
      'createTasks batch-upserts with fresh UUIDs and returns entities',
      () async {
        when(
          () => mockLocalDataSource.upsertTasks(any()),
        ).thenAnswer((_) async {});

        final result = await repository.createTasks([
          TaskEntity(id: 'imported-1', title: 'One', updatedAt: baseDate),
          TaskEntity(
            id: 'imported-2',
            title: 'Two',
            isCompleted: true,
            updatedAt: baseDate,
          ),
        ]);

        expect(result.failure, isNull);
        expect(result.tasks, hasLength(2));
        expect(result.tasks!.every((t) => uuidV4Regex.hasMatch(t.id)), isTrue);
        expect(
          result.tasks!.every((t) => !t.isSynced && !t.isCompleted),
          isTrue,
        );
        expect(result.tasks!.map((t) => t.title), ['One', 'Two']);

        final captured =
            verify(
                  () => mockLocalDataSource.upsertTasks(captureAny()),
                ).captured.single
                as List<TaskModel>;
        expect(captured, hasLength(2));
        verifyNever(() => mockLocalDataSource.upsertTask(any()));
      },
    );

    test(
      'getTasks reads active tasks and maps TaskModel to TaskEntity',
      () async {
        final models = [
          makeModel(id: '1', title: 'First'),
          makeModel(id: '2', title: 'Second', isCompleted: true),
        ];
        when(
          () => mockLocalDataSource.getActiveTasks(),
        ).thenAnswer((_) async => models);

        final result = await repository.getTasks();

        expect(result.failure, isNull);
        expect(result.tasks, hasLength(2));
        expect(result.tasks, equals(models.map((m) => m.toEntity()).toList()));
        verify(() => mockLocalDataSource.getActiveTasks()).called(1);
      },
    );

    group('getTaskById', () {
      test('returns null task when record is missing', () async {
        when(
          () => mockLocalDataSource.getTaskById('missing'),
        ).thenAnswer((_) async => null);

        final result = await repository.getTaskById('missing');

        expect(result.failure, isNull);
        expect(result.task, isNull);
      });

      test('returns null task when record is soft-deleted', () async {
        when(
          () => mockLocalDataSource.getTaskById('deleted-1'),
        ).thenAnswer((_) async => makeModel(id: 'deleted-1', isDeleted: true));

        final result = await repository.getTaskById('deleted-1');

        expect(result.failure, isNull);
        expect(result.task, isNull);
      });

      test(
        'returns mapped TaskEntity when record exists and is active',
        () async {
          final model = makeModel(id: 'active-1', title: 'Active');
          when(
            () => mockLocalDataSource.getTaskById('active-1'),
          ).thenAnswer((_) async => model);

          final result = await repository.getTaskById('active-1');

          expect(result.failure, isNull);
          expect(result.task, equals(model.toEntity()));
        },
      );
    });

    test('updateTask stamps isSynced: false and fresh UTC updatedAt', () async {
      when(
        () => mockLocalDataSource.upsertTask(any()),
      ).thenAnswer((_) async {});

      final oldTimestamp = DateTime.utc(2025, 1, 1);
      final entity = makeModel(
        id: 'task-42',
        title: 'Updated title',
        isSynced: true,
        updatedAt: oldTimestamp,
      ).toEntity();

      final result = await repository.updateTask(entity);

      expect(result.failure, isNull);
      expect(result.task, isNotNull);
      expect(result.task!.isSynced, isFalse);
      expect(result.task!.updatedAt.isUtc, isTrue);
      expect(result.task!.updatedAt.isAfter(oldTimestamp), isTrue);

      final captured =
          verify(
                () => mockLocalDataSource.upsertTask(captureAny()),
              ).captured.single
              as TaskModel;

      expect(captured.id, 'task-42');
      expect(captured.isSynced, isFalse);
      expect(captured.updatedAt.isUtc, isTrue);
      expect(captured.updatedAt.isAfter(oldTimestamp), isTrue);
    });

    group('toggleComplete', () {
      test(
        'flips isCompleted, sets isSynced: false, and persists update',
        () async {
          final existing = makeModel(
            id: 'task-toggle',
            isCompleted: false,
            isSynced: true,
            updatedAt: DateTime.utc(2025, 5, 1),
          );
          when(
            () => mockLocalDataSource.getTaskById('task-toggle'),
          ).thenAnswer((_) async => existing);
          when(
            () => mockLocalDataSource.upsertTask(any()),
          ).thenAnswer((_) async {});

          final result = await repository.toggleComplete('task-toggle');

          expect(result.failure, isNull);
          expect(result.task, isNotNull);
          expect(result.task!.isCompleted, isTrue);
          expect(result.task!.isSynced, isFalse);
          expect(result.task!.updatedAt.isUtc, isTrue);
          expect(result.task!.updatedAt.isAfter(existing.updatedAt), isTrue);

          final captured =
              verify(
                    () => mockLocalDataSource.upsertTask(captureAny()),
                  ).captured.single
                  as TaskModel;
          expect(captured.isCompleted, isTrue);
          expect(captured.isSynced, isFalse);
        },
      );

      test('returns CacheFailure when task is missing', () async {
        when(
          () => mockLocalDataSource.getTaskById('unknown'),
        ).thenAnswer((_) async => null);

        final result = await repository.toggleComplete('unknown');

        expect(result.task, isNull);
        expect(result.failure, isA<CacheFailure>());
        verifyNever(() => mockLocalDataSource.upsertTask(any()));
      });

      test('returns CacheFailure when task is soft-deleted', () async {
        when(
          () => mockLocalDataSource.getTaskById('deleted'),
        ).thenAnswer((_) async => makeModel(id: 'deleted', isDeleted: true));

        final result = await repository.toggleComplete('deleted');

        expect(result.task, isNull);
        expect(result.failure, isA<CacheFailure>());
        verifyNever(() => mockLocalDataSource.upsertTask(any()));
      });

      test(
        'sets completedAt on daily recurring task and inserts next-day uncompleted, unsynced task with reset subtasks',
        () async {
          final dueDate = DateTime.utc(2027, 3, 10, 9, 0);
          final existing = TaskModel(
            id: 'recurring-1',
            title: 'Daily Standup',
            description: 'Prep notes',
            priority: TaskPriority.high,
            dueDate: dueDate,
            isCompleted: false,
            isSynced: true,
            updatedAt: DateTime.utc(2027, 3, 9, 8, 0),
            category: TaskCategory.work,
            recurrence: TaskRecurrence.daily,
            subtasks: const [
              SubTask(id: 'sub-1', title: 'Check PRs', isCompleted: true),
              SubTask(id: 'sub-2', title: 'Update board', isCompleted: true),
            ],
            reminderMinutes: 10,
          );

          when(
            () => mockLocalDataSource.getTaskById('recurring-1'),
          ).thenAnswer((_) async => existing);
          when(
            () => mockLocalDataSource.getActiveTasks(),
          ).thenAnswer((_) async => [existing]);
          when(
            () => mockLocalDataSource.upsertTask(any()),
          ).thenAnswer((_) async {});

          final result = await repository.toggleComplete('recurring-1');

          expect(result.failure, isNull);
          expect(result.task, isNotNull);
          expect(result.task!.isCompleted, isTrue);
          expect(result.task!.isSynced, isFalse);
          expect(result.task!.completedAt, isNotNull);
          expect(result.task!.completedAt!.isUtc, isTrue);

          final captured = verify(
            () => mockLocalDataSource.upsertTask(captureAny()),
          ).captured;
          expect(captured, hasLength(2));

          final completedModel = captured[0] as TaskModel;
          expect(completedModel.id, 'recurring-1');
          expect(completedModel.isCompleted, isTrue);
          expect(completedModel.completedAt, isNotNull);

          final nextModel = captured[1] as TaskModel;
          expect(nextModel.id, isNot('recurring-1'));
          expect(nextModel.title, existing.title);
          expect(nextModel.description, existing.description);
          expect(nextModel.priority, existing.priority);
          expect(nextModel.category, TaskCategory.work);
          expect(nextModel.recurrence, TaskRecurrence.daily);
          expect(nextModel.reminderMinutes, 10);
          expect(nextModel.isCompleted, isFalse);
          expect(nextModel.isSynced, isFalse);
          expect(nextModel.completedAt, isNull);
          expect(
            nextModel.dueDate,
            dueDate.toLocal().add(const Duration(days: 1)).toUtc(),
          );
          expect(nextModel.subtasks, const [
            SubTask(id: 'sub-1', title: 'Check PRs', isCompleted: false),
            SubTask(id: 'sub-2', title: 'Update board', isCompleted: false),
          ]);
        },
      );
    });

    test(
      'deleteTask delegates to markSoftDeleted with id and UTC updatedAt',
      () async {
        when(
          () => mockLocalDataSource.markSoftDeleted(any(), any()),
        ).thenAnswer((_) async {});

        final result = await repository.deleteTask('task-del');

        expect(result.failure, isNull);

        final captured = verify(
          () => mockLocalDataSource.markSoftDeleted('task-del', captureAny()),
        ).captured;
        final timestamp = captured.single as DateTime;
        expect(timestamp.isUtc, isTrue);
      },
    );

    test(
      'maps CacheException to CacheFailure across repository methods',
      () async {
        const exception = CacheException(message: 'SQLite disk full');

        when(() => mockLocalDataSource.getActiveTasks()).thenThrow(exception);
        when(() => mockLocalDataSource.getTaskById(any())).thenThrow(exception);
        when(() => mockLocalDataSource.upsertTask(any())).thenThrow(exception);
        when(
          () => mockLocalDataSource.markSoftDeleted(any(), any()),
        ).thenThrow(exception);

        final getTasksResult = await repository.getTasks();
        expect(
          getTasksResult.failure,
          const CacheFailure(message: 'SQLite disk full'),
        );
        expect(getTasksResult.tasks, isNull);

        final getByIdResult = await repository.getTaskById('1');
        expect(
          getByIdResult.failure,
          const CacheFailure(message: 'SQLite disk full'),
        );
        expect(getByIdResult.task, isNull);

        final createResult = await repository.createTask(
          title: 'Fail',
          priority: TaskPriority.low,
        );
        expect(
          createResult.failure,
          const CacheFailure(message: 'SQLite disk full'),
        );
        expect(createResult.task, isNull);

        final updateResult = await repository.updateTask(
          makeModel().toEntity(),
        );
        expect(
          updateResult.failure,
          const CacheFailure(message: 'SQLite disk full'),
        );
        expect(updateResult.task, isNull);

        final toggleResult = await repository.toggleComplete('1');
        expect(
          toggleResult.failure,
          const CacheFailure(message: 'SQLite disk full'),
        );
        expect(toggleResult.task, isNull);

        final deleteResult = await repository.deleteTask('1');
        expect(
          deleteResult.failure,
          const CacheFailure(message: 'SQLite disk full'),
        );
      },
    );
  });
}
