import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/features/unlocks/presentation/pages/unlocks_page.dart';
import 'package:syncpulse/features/unlocks/presentation/widgets/unlock_preview_sheet.dart';

void main() {
  testWidgets('tapping Streak Widget opens read-only preview sheet', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: UnlocksPage(
          availablePoints: 5,
          lifetimePoints: 5,
          currentRating: 800,
          tierName: 'Newbie',
        ),
      ),
    );

    await tester.tap(find.text('Streak Widget'));
    await tester.pumpAndSettle();

    expect(find.byType(UnlockPreviewSheet), findsOneWidget);
    expect(find.text('KEYSTONE · STREAK WIDGET'), findsOneWidget);
    expect(find.textContaining('Preview only'), findsOneWidget);
    expect(find.text('Close Preview'), findsOneWidget);
  });

  testWidgets('tapping Norse Theme opens live Focus theme preview', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: UnlocksPage(
          availablePoints: 5,
          lifetimePoints: 5,
          currentRating: 800,
          tierName: 'Newbie',
        ),
      ),
    );

    await tester.tap(find.text('Norse Theme'));
    await tester.pumpAndSettle();

    expect(find.byType(UnlockPreviewSheet), findsOneWidget);
    expect(find.text('FOCUS · NORSE'), findsOneWidget);
    expect(find.text('49 : 52'), findsOneWidget);
  });
}
