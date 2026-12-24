import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/core/theme/app_theme.dart';
import 'package:syncpulse/features/tasks/presentation/widgets/backup_restore_sheet.dart';
import 'package:syncpulse/features/tasks/presentation/widgets/sync_summary_sheet.dart';

Widget _wrap(Widget child, {ThemeData? theme}) {
  return MaterialApp(
    theme: theme ?? AppTheme.darkTheme,
    home: Scaffold(body: child),
  );
}

void main() {
  group('BackupRestoreSheet', () {
    testWidgets('saves backup and displays inline success message', (
      tester,
    ) async {
      var saveCalls = 0;

      await tester.pumpWidget(
        _wrap(
          BackupRestoreSheet(
            onSaveBackup: () async {
              saveCalls++;
              return true;
            },
            onRestoreBackup: (_) async => null,
          ),
        ),
      );

      expect(find.text('Backup & Restore'), findsOneWidget);
      await tester.tap(find.text('Save Backup (.json)'));
      await tester.pumpAndSettle();

      expect(saveCalls, 1);
      expect(find.text('Backup saved successfully.'), findsOneWidget);
    });

    testWidgets('shows cancelled message when save returns false', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          BackupRestoreSheet(
            onSaveBackup: () async => false,
            onRestoreBackup: (_) async => null,
          ),
        ),
      );

      await tester.tap(find.text('Save Backup (.json)'));
      await tester.pumpAndSettle();

      expect(find.text('Backup cancelled.'), findsOneWidget);
    });

    testWidgets('defaults to Merge and restores without confirmation dialog', (
      tester,
    ) async {
      bool? capturedReplaceMode;

      await tester.pumpWidget(
        _wrap(
          BackupRestoreSheet(
            onSaveBackup: () async => true,
            onRestoreBackup: (replaceMode) async {
              capturedReplaceMode = replaceMode;
              return 'Merged 12 tasks and 4 focus sessions.';
            },
          ),
        ),
      );

      await tester.tap(find.text('Restore from File (.json)'));
      await tester.pumpAndSettle();

      expect(find.text('Replace all local data?'), findsNothing);
      expect(capturedReplaceMode, isFalse);
      expect(find.text('Merged 12 tasks and 4 focus sessions.'), findsOneWidget);
    });

    testWidgets(
      'switches to Replace, cancels dialog without invoking callback, then confirms and restores',
      (tester) async {
        final calls = <bool>[];

        await tester.pumpWidget(
          _wrap(
            BackupRestoreSheet(
              onSaveBackup: () async => true,
              onRestoreBackup: (replaceMode) async {
                calls.add(replaceMode);
                return 'Replaced local data with 8 tasks.';
              },
            ),
          ),
        );

        await tester.tap(find.text('Replace'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Restore from File (.json)'));
        await tester.pumpAndSettle();

        expect(find.text('Replace all local data?'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        expect(calls, isEmpty);

        await tester.tap(find.text('Restore from File (.json)'));
        await tester.pumpAndSettle();

        expect(find.text('Replace all local data?'), findsOneWidget);
        // Tap the Replace button inside the confirmation dialog.
        await tester.tap(find.widgetWithText(FilledButton, 'Replace'));
        await tester.pumpAndSettle();

        expect(calls, [true]);
        expect(find.text('Replaced local data with 8 tasks.'), findsOneWidget);
      },
    );
  });

  group('SyncSummarySheet', () {
    testWidgets('shows Never synced when timestamp is null', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SyncSummarySheet(
            summaryText: 'No sync has run yet.',
            rows: [],
          ),
        ),
      );

      expect(find.text('Last Sync'), findsOneWidget);
      expect(find.text('Never synced'), findsOneWidget);
      expect(find.text('No sync has run yet.'), findsOneWidget);
      expect(find.text('No table activity recorded yet.'), findsOneWidget);
    });

    testWidgets(
      'renders summary, timestamp, pushed/pulled/error rows, and triggers Sync Now',
      (tester) async {
        var syncNowTapped = 0;

        await tester.pumpWidget(
          _wrap(
            SyncSummarySheet(
              lastSyncedLabel: 'Today, 09:15',
              summaryText: 'Synced 3 tasks and 2 sessions. 1 table needs attention.',
              rows: const [
                (label: 'Tasks', pushed: 2, pulled: 1, error: null),
                (label: 'Focus Sessions', pushed: 0, pulled: 2, error: null),
                (label: 'Daily Plan', pushed: 0, pulled: 0, error: 'Server timeout'),
              ],
              onSyncNow: () => syncNowTapped++,
            ),
          ),
        );

        expect(find.text('Last Sync'), findsOneWidget);
        expect(find.text('Today, 09:15'), findsOneWidget);
        expect(
          find.text('Synced 3 tasks and 2 sessions. 1 table needs attention.'),
          findsOneWidget,
        );
        expect(find.text('Tasks'), findsOneWidget);
        expect(find.text('↑ 2 pushed  ·  ↓ 1 pulled'), findsOneWidget);
        expect(find.text('Focus Sessions'), findsOneWidget);
        expect(find.text('↑ 0 pushed  ·  ↓ 2 pulled'), findsOneWidget);
        expect(find.text('Daily Plan'), findsOneWidget);
        expect(find.text('Server timeout'), findsOneWidget);

        await tester.tap(find.text('Sync Now'));
        await tester.pump();
        expect(syncNowTapped, 1);
      },
    );
  });
}
