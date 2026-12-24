import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';
import 'package:syncpulse/features/tasks/presentation/widgets/task_form_bottom_sheet.dart';

void main() {
  Widget wrapSheet(TaskEntity? initialTask) {
    return MaterialApp(
      home: Scaffold(
        body: TaskFormBottomSheet(initialTask: initialTask),
      ),
    );
  }

  testWidgets(
    'selecting custom minutes (45) updates reminder pill label to 45m before',
    (tester) async {
      final task = TaskEntity(
        id: 't-custom-rem',
        title: 'Write report',
        dueDate: DateTime(2026, 12, 25, 14, 0),
        updatedAt: DateTime(2026, 12, 24),
      );

      await tester.pumpWidget(wrapSheet(task));
      await tester.pumpAndSettle();

      final customPill = find.text('Custom');
      await tester.ensureVisible(customPill);
      await tester.tap(customPill);
      await tester.pumpAndSettle();

      expect(find.text('Custom reminder'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Minutes before due time'),
        '45',
      );
      await tester.tap(find.text('Set'));
      await tester.pumpAndSettle();

      expect(find.text('45m before'), findsOneWidget);
      expect(find.text('Custom'), findsNothing);
    },
  );

  testWidgets('adding a custom tag pill renders it in the form', (tester) async {
    await tester.pumpWidget(wrapSheet(null));
    await tester.pumpAndSettle();

    final addTagChip = find.text('+ Tag');
    await tester.ensureVisible(addTagChip);
    await tester.tap(addTagChip);
    await tester.pumpAndSettle();

    expect(find.text('Add tag'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Tag name'),
      'Deep Work',
    );
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('Deep Work'), findsOneWidget);
  });
}
