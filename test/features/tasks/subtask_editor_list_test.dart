import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/features/tasks/data/task_order_store.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';
import 'package:syncpulse/features/tasks/presentation/widgets/subtask_editor_list.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: child,
      ),
    ),
  );
}

void main() {
  final sample = [
    const SubTask(id: 's1', title: 'Write outline', isCompleted: true),
    const SubTask(id: 's2', title: 'Draft section', isCompleted: false),
    const SubTask(id: 's3', title: 'Review notes', isCompleted: false),
  ];

  group('SubtaskEditorList', () {
    testWidgets('shows checklist progress count', (tester) async {
      await tester.pumpWidget(
        _wrap(SubtaskEditorList(subtasks: sample, onChanged: (_) {})),
      );

      expect(find.text('1 / 3'), findsOneWidget);
      expect(find.byType(ReorderableListView), findsOneWidget);
      expect(find.byIcon(Icons.drag_indicator_rounded), findsNWidgets(3));
    });

    testWidgets('inline edits subtask title on tap and Enter', (tester) async {
      List<SubTask>? latest;
      await tester.pumpWidget(
        _wrap(
          SubtaskEditorList(
            subtasks: sample,
            onChanged: (next) => latest = next,
          ),
        ),
      );

      await tester.tap(find.text('Draft section'));
      await tester.pumpAndSettle();

      final field = find.byType(TextField);
      expect(field, findsOneWidget);
      await tester.enterText(field, 'Draft final section');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(latest, isNotNull);
      expect(latest![1].id, 's2');
      expect(latest![1].title, 'Draft final section');
    });

    testWidgets('adds a new subtask from quick Add subtask row', (
      tester,
    ) async {
      List<SubTask>? latest;
      await tester.pumpWidget(
        _wrap(
          SubtaskEditorList(
            subtasks: sample,
            onChanged: (next) => latest = next,
          ),
        ),
      );

      await tester.tap(find.text('Add subtask'));
      await tester.pumpAndSettle();

      final field = find.byType(TextField);
      expect(field, findsOneWidget);
      await tester.enterText(field, 'Ship release');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(latest, isNotNull);
      expect(latest!.length, 4);
      expect(latest!.last.title, 'Ship release');
      expect(latest!.last.isCompleted, isFalse);
    });

    testWidgets('deletes subtask and invokes onDeleted with index', (
      tester,
    ) async {
      List<SubTask>? latest;
      SubTask? deletedSub;
      int? deletedIndex;

      await tester.pumpWidget(
        _wrap(
          SubtaskEditorList(
            subtasks: sample,
            onChanged: (next) => latest = next,
            onDeleted: (sub, index) {
              deletedSub = sub;
              deletedIndex = index;
            },
          ),
        ),
      );

      final deleteButtons = find.byTooltip('Delete subtask');
      expect(deleteButtons, findsNWidgets(3));
      await tester.tap(deleteButtons.at(1));
      await tester.pumpAndSettle();

      expect(deletedSub?.id, 's2');
      expect(deletedIndex, 1);
      expect(latest?.map((s) => s.id).toList(), ['s1', 's3']);
    });

    testWidgets('promotes subtask when promote icon is tapped', (tester) async {
      SubTask? promoted;

      await tester.pumpWidget(
        _wrap(
          SubtaskEditorList(
            subtasks: sample,
            onChanged: (_) {},
            onPromote: (sub) => promoted = sub,
          ),
        ),
      );

      final promoteButtons = find.byIcon(Icons.open_in_new_rounded);
      expect(promoteButtons, findsNWidgets(3));
      await tester.tap(promoteButtons.first);
      await tester.pumpAndSettle();

      expect(promoted?.id, 's1');
      expect(promoted?.title, 'Write outline');
    });

    testWidgets('reorders subtasks via ReorderableListView', (tester) async {
      List<SubTask>? latest;

      await tester.pumpWidget(
        _wrap(
          SubtaskEditorList(
            subtasks: sample,
            onChanged: (next) => latest = next,
          ),
        ),
      );

      final list = tester.widget<ReorderableListView>(
        find.byType(ReorderableListView),
      );
      list.onReorder?.call(0, 3);
      await tester.pumpAndSettle();

      expect(latest?.map((s) => s.id).toList(), ['s2', 's3', 's1']);
    });

    testWidgets('invokes onToggle when checkbox is tapped', (tester) async {
      SubTask? toggled;

      await tester.pumpWidget(
        _wrap(
          SubtaskEditorList(
            subtasks: sample,
            onChanged: (_) {},
            onToggle: (sub) => toggled = sub,
          ),
        ),
      );

      await tester.tap(find.byType(Checkbox).at(1));
      await tester.pumpAndSettle();

      expect(toggled?.id, 's2');
    });
  });

  group('TaskOrderStore.applyOrder', () {
    test('orders known IDs first and preserves trailing relative order', () {
      final now = DateTime.utc(2026, 1, 1);
      final tasks = [
        TaskEntity(id: 'a', title: 'A', updatedAt: now),
        TaskEntity(id: 'b', title: 'B', updatedAt: now),
        TaskEntity(id: 'c', title: 'C', updatedAt: now),
        TaskEntity(id: 'd', title: 'D', updatedAt: now),
      ];

      final ordered = TaskOrderStore.applyOrder(tasks, ['c', 'a']);
      expect(ordered.map((t) => t.id).toList(), ['c', 'a', 'b', 'd']);
    });
  });
}
