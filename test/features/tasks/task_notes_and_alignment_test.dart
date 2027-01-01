import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/core/theme/app_theme.dart';
import 'package:syncpulse/core/theme/liquid_glass.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';
import 'package:syncpulse/features/tasks/presentation/widgets/task_card.dart';
import 'package:syncpulse/features/tasks/presentation/widgets/task_notes_sheet.dart';

void main() {
  testWidgets('TaskNotesSheet saves trimmed note and clears to null', (tester) async {
    String? saved = 'sentinel';
    final task = TaskEntity(
      id: 't1',
      title: 'Study Graphs',
      description: 'Initial note',
      updatedAt: DateTime.utc(2027, 1, 1),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: TaskNotesSheet(
            task: task,
            onSave: (v) => saved = v,
          ),
        ),
      ),
    );
    expect(find.text('Study Graphs'), findsOneWidget);
    expect(find.text('Clear Notes'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '  ملاحظة جديدة  ');
    await tester.tap(find.text('Save Notes'));
    await tester.pump();
    expect(saved, 'ملاحظة جديدة');
  });

  testWidgets('TaskNotesSheet Clear Notes emits null', (tester) async {
    String? saved = 'keep';
    final task = TaskEntity(
      id: 't2',
      title: 'Read',
      description: 'Old',
      updatedAt: DateTime.utc(2027, 1, 1),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: TaskNotesSheet(
            task: task,
            onSave: (v) => saved = v,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Clear Notes'));
    await tester.pump();
    expect(saved, isNull);
  });

  testWidgets('TaskCard triggers onLongPress for quick notes', (tester) async {
    var held = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: TaskCard(
            task: TaskEntity(
              id: 't3',
              title: 'Hold me',
              updatedAt: DateTime.utc(2027, 1, 1),
            ),
            onToggleComplete: () {},
            onTap: () {},
            onDelete: () {},
            onLongPress: () => held = true,
          ),
        ),
      ),
    );
    await tester.longPress(find.text('Hold me'));
    expect(held, isTrue);
  });

  testWidgets('GlassButton centers icon+label horizontally and vertically', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                GlassButton(
                  label: 'Start Focus Block',
                  icon: Icons.timer_outlined,
                  onPressed: () {},
                ),
                const SizedBox(height: 10),
                GlassButton(
                  label: 'Edit Task',
                  icon: Icons.edit_outlined,
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final buttons = find.byType(GlassButton);
    final rows = find.descendant(of: buttons, matching: find.byType(Row));
    for (var i = 0; i < 2; i++) {
      final btnCenter = tester.getCenter(buttons.at(i));
      final rowCenter = tester.getCenter(rows.at(i));
      expect((rowCenter.dx - btnCenter.dx).abs(), lessThanOrEqualTo(1.0));
      expect((rowCenter.dy - btnCenter.dy).abs(), lessThanOrEqualTo(1.0));
    }
  });
}
