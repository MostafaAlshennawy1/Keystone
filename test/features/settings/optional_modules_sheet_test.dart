import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/features/settings/presentation/widgets/optional_modules_sheet.dart';

void main() {
  Widget buildSubject({
    required bool isEnabled,
    required ValueChanged<bool> onToggle,
    VoidCallback? onOpen,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: OptionalModulesSheet(
          isCodeforcesEnabled: isEnabled,
          onToggleCodeforces: onToggle,
          onOpenCodeforces: onOpen,
        ),
      ),
    );
  }

  test('exposes stable codeforcesEnabledKey constant', () {
    expect(
      OptionalModulesSheet.codeforcesEnabledKey,
      'module.codeforces.enabled',
    );
  });

  testWidgets('hides Open Codeforces when disabled and forwards toggle true', (
    tester,
  ) async {
    bool? toggledValue;

    await tester.pumpWidget(
      buildSubject(
        isEnabled: false,
        onToggle: (value) => toggledValue = value,
        onOpen: () {},
      ),
    );

    expect(find.text('SETTINGS'), findsOneWidget);
    expect(find.text('Optional Modules'), findsOneWidget);
    expect(find.text('Codeforces'), findsOneWidget);
    expect(
      find.text(
        'Auto-verify accepted solves, upsolve queue, tag mastery & contests.',
      ),
      findsOneWidget,
    );
    expect(find.text('Open Codeforces'), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey(OptionalModulesSheet.codeforcesEnabledKey)),
    );
    await tester.pump();

    expect(toggledValue, isTrue);
  });

  testWidgets('shows Open Codeforces when enabled and invokes callbacks', (
    tester,
  ) async {
    bool? toggledValue;
    var opened = false;

    await tester.pumpWidget(
      buildSubject(
        isEnabled: true,
        onToggle: (value) => toggledValue = value,
        onOpen: () => opened = true,
      ),
    );

    expect(find.text('Open Codeforces'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);

    await tester.tap(find.text('Open Codeforces'));
    await tester.pump();
    expect(opened, isTrue);

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(toggledValue, isFalse);
  });
}
