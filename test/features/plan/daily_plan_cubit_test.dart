import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/core/time/clock.dart';
import 'package:syncpulse/features/plan/data/daily_plan_repository.dart';
import 'package:syncpulse/features/plan/domain/plan_generator.dart';
import 'package:syncpulse/features/plan/presentation/cubit/daily_plan_cubit.dart';
import 'package:syncpulse/features/plan/presentation/cubit/daily_plan_state.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';

class _FakeDailyPlanRepository implements DailyPlanRepository {
  final Map<String, List<PlanSlotItem>> store = {};
  int generateCalls = 0;
  int saveCalls = 0;
  List<PlanSlotItem>? lastSavedSlots;
  String? lastSavedDay;

  @override
  Future<List<PlanSlotItem>> getPlanForDay(String day) async {
    return List<PlanSlotItem>.unmodifiable(store[day] ?? const []);
  }

  @override
  Future<void> savePlan(String day, List<PlanSlotItem> slots) async {
    saveCalls++;
    lastSavedDay = day;
    final ordered = List<PlanSlotItem>.from(slots)
      ..sort((a, b) => a.slotIndex.compareTo(b.slotIndex));
    lastSavedSlots = List<PlanSlotItem>.unmodifiable(ordered);
    store[day] = lastSavedSlots!;
  }

  @override
  Future<List<PlanSlotItem>> generateAndPersist(
    String today,
    List<BacklogCandidate> backlog,
  ) async {
    generateCalls++;
    final existingToday = await getPlanForDay(today);
    final yesterday = await getPlanForDay(_previousDay(today));
    final generated = PlanGenerator.generate(
      today: today,
      existingToday: existingToday,
      yesterdayUnfinished: yesterday.where((s) => !s.isDone).toList(),
      backlog: backlog,
    );
    await savePlan(today, generated);
    return generated;
  }

  static String _previousDay(String day) {
    final parts = day.split('-');
    final dt = DateTime.utc(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    ).subtract(const Duration(days: 1));
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}

TaskEntity _task(
  String id,
  String title, {
  TaskPriority priority = TaskPriority.medium,
  TaskCategory category = TaskCategory.general,
  bool isCompleted = false,
  bool isDeleted = false,
}) {
  return TaskEntity(
    id: id,
    title: title,
    priority: priority,
    category: category,
    isCompleted: isCompleted,
    isDeleted: isDeleted,
    updatedAt: DateTime(2026, 12, 24, 9, 0),
  );
}

void main() {
  late _FakeDailyPlanRepository repo;
  late FixedClock clock;
  late DailyPlanCubit cubit;

  setUp(() {
    repo = _FakeDailyPlanRepository();
    clock = FixedClock(DateTime(2026, 12, 24, 10, 30));
    cubit = DailyPlanCubit(repository: repo, clock: clock);
  });

  tearDown(() async {
    await cubit.close();
  });

  test('formatDay formats local date as YYYY-MM-DD', () {
    expect(DailyPlanCubit.formatDay(DateTime(2026, 1, 5, 23, 59)), '2026-01-05');
    expect(
      DailyPlanCubit.formatDay(DateTime(2026, 12, 24, 0, 1)),
      '2026-12-24',
    );
  });

  test('loadForToday emits empty when no saved plan, tasks, or carry-overs', () async {
    await cubit.loadForToday(const []);

    expect(repo.generateCalls, 0);
    expect(
      cubit.state,
      const DailyPlanLoaded(
        day: '2026-12-24',
        slots: [],
        carriedOverCount: 0,
      ),
    );
  });

  test('loadForToday generates and counts real carry-overs from yesterday', () async {
    repo.store['2026-12-23'] = const [
      PlanSlotItem(slotIndex: 0, taskId: 'y1', title: 'Carry 1'),
      PlanSlotItem(slotIndex: 1, taskId: 'y2', title: 'Done yesterday', isDone: true),
      PlanSlotItem(slotIndex: 2, taskId: 'y3', title: 'Carry 2'),
    ];

    await cubit.loadForToday([
      _task('t1', 'New Study Task', category: TaskCategory.study, priority: TaskPriority.high),
    ]);

    expect(repo.generateCalls, 1);
    final loaded = cubit.state as DailyPlanLoaded;
    expect(loaded.day, '2026-12-24');
    expect(loaded.slots.length, 3);
    expect(loaded.carriedOverCount, 2);
    expect(loaded.slots[0].carriedFrom, '2026-12-23');
    expect(loaded.slots[1].carriedFrom, '2026-12-23');
    expect(loaded.slots[2].taskId, 't1');
    expect(loaded.slots[2].carriedFrom, isNull);
  });

  test('loadForToday computes carriedOverCount excluding completed carried slots', () async {
    repo.store['2026-12-24'] = const [
      PlanSlotItem(
        slotIndex: 0,
        taskId: 'c1',
        title: 'Still carried',
        carriedFrom: '2026-12-23',
        isDone: false,
      ),
      PlanSlotItem(
        slotIndex: 1,
        taskId: 'c2',
        title: 'Finished carried',
        carriedFrom: '2026-12-23',
        isDone: true,
      ),
      PlanSlotItem(
        slotIndex: 2,
        taskId: 't3',
        title: 'Normal slot',
      ),
    ];

    await cubit.loadForToday(const []);

    expect(repo.generateCalls, 0);
    final loaded = cubit.state as DailyPlanLoaded;
    expect(loaded.carriedOverCount, 1);
  });

  test('loadForToday generates when backlog is empty if yesterday has unfinished items', () async {
    repo.store['2026-12-23'] = const [
      PlanSlotItem(slotIndex: 0, title: 'Unfinished note', source: PlanSlotItem.sourceAssistant),
    ];

    await cubit.loadForToday(const []);

    expect(repo.generateCalls, 1);
    final loaded = cubit.state as DailyPlanLoaded;
    expect(loaded.slots.length, 1);
    expect(loaded.carriedOverCount, 1);
    expect(loaded.slots.single.title, 'Unfinished note');
  });

  test('syncWithTasks marks matching slot done without deleting manual/assistant slots or re-indexing', () async {
    repo.store['2026-12-24'] = const [
      PlanSlotItem(
        slotIndex: 0,
        taskId: 't1',
        title: 'Task 1',
        source: PlanSlotItem.sourceManual,
      ),
      PlanSlotItem(
        slotIndex: 2,
        title: 'Assistant note',
        source: PlanSlotItem.sourceAssistant,
      ),
    ];

    await cubit.loadForToday(const []);
    await cubit.syncWithTasks([
      _task('t1', 'Task 1', isCompleted: true),
    ]);

    final loaded = cubit.state as DailyPlanLoaded;
    expect(loaded.slots.length, 2);
    expect(loaded.slots[0].slotIndex, 0);
    expect(loaded.slots[0].isDone, isTrue);
    expect(loaded.slots[0].source, PlanSlotItem.sourceManual);
    expect(loaded.slots[1].slotIndex, 2);
    expect(loaded.slots[1].isDone, isFalse);
    expect(loaded.slots[1].source, PlanSlotItem.sourceAssistant);
    expect(repo.saveCalls, 1);
  });

  test('assignTaskToSlot prevents duplicate taskIds and preserves other slot indices', () async {
    repo.store['2026-12-24'] = const [
      PlanSlotItem(slotIndex: 0, taskId: 't1', title: 'Task 1'),
      PlanSlotItem(slotIndex: 2, taskId: 't2', title: 'Task 2'),
    ];

    await cubit.loadForToday(const []);
    await cubit.assignTaskToSlot(1, _task('t1', 'Task 1'));

    final loaded = cubit.state as DailyPlanLoaded;
    expect(loaded.slots.map((s) => s.slotIndex).toList(), [1, 2]);
    expect(loaded.slots[0].taskId, 't1');
    expect(loaded.slots[0].source, PlanSlotItem.sourceManual);
    expect(loaded.slots[1].slotIndex, 2);
    expect(loaded.slots[1].taskId, 't2');
    expect(repo.lastSavedSlots!.map((s) => s.slotIndex).toList(), [1, 2]);
  });

  test('clearSlot removes target slot while keeping original indices of remaining slots', () async {
    repo.store['2026-12-24'] = const [
      PlanSlotItem(slotIndex: 0, taskId: 't0', title: 'Zero'),
      PlanSlotItem(slotIndex: 1, taskId: 't1', title: 'One'),
      PlanSlotItem(slotIndex: 2, taskId: 't2', title: 'Two'),
    ];

    await cubit.loadForToday(const []);
    await cubit.clearSlot(1);

    final loaded = cubit.state as DailyPlanLoaded;
    expect(loaded.slots.map((s) => s.slotIndex).toList(), [0, 2]);
    expect(loaded.slots[0].taskId, 't0');
    expect(loaded.slots[1].taskId, 't2');
    expect(repo.lastSavedDay, '2026-12-24');
    expect(repo.lastSavedSlots!.map((s) => s.slotIndex).toList(), [0, 2]);
  });

  test('toggleSlotDone persists, updates carriedOverCount, and calls onTaskSync when taskId is present', () async {
    repo.store['2026-12-24'] = const [
      PlanSlotItem(
        slotIndex: 0,
        taskId: 't1',
        title: 'Carried task',
        carriedFrom: '2026-12-23',
      ),
      PlanSlotItem(
        slotIndex: 1,
        title: 'No taskId slot',
      ),
    ];

    await cubit.loadForToday(const []);
    final synced = <(String, bool)>[];

    await cubit.toggleSlotDone(
      0,
      onTaskSync: (taskId, isDone) => synced.add((taskId, isDone)),
    );

    var loaded = cubit.state as DailyPlanLoaded;
    expect(loaded.slotAt(0)?.isDone, isTrue);
    expect(loaded.carriedOverCount, 0);
    expect(synced, [('t1', true)]);

    await cubit.toggleSlotDone(
      1,
      onTaskSync: (taskId, isDone) => synced.add((taskId, isDone)),
    );

    loaded = cubit.state as DailyPlanLoaded;
    expect(loaded.slotAt(1)?.isDone, isTrue);
    expect(synced, [('t1', true)]); // unchanged because slot 1 has null taskId
  });
}
