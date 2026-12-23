import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/core/sync/sync_service.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';
import 'package:syncpulse/features/tasks/presentation/cubit/sync_state.dart';
import 'package:syncpulse/features/tasks/presentation/widgets/calendar_agenda_view.dart';
import 'package:syncpulse/features/tasks/presentation/widgets/sync_status_banner.dart';
import 'package:syncpulse/features/tasks/presentation/widgets/task_card.dart';

void main() {
  Widget wrapWithApp(Widget child) {
    return MaterialApp(home: Scaffold(body: child));
  }

  group('TaskCard', () {
    final dueDate = DateTime.utc(2026, 6, 15, 12, 0);

    TaskEntity buildTask({
      bool isCompleted = false,
      bool isSynced = false,
      TaskPriority priority = TaskPriority.high,
    }) {
      return TaskEntity(
        id: 'task-1',
        title: 'Prepare release notes',
        description: 'Summarize sprint items',
        priority: priority,
        dueDate: dueDate,
        isCompleted: isCompleted,
        isSynced: isSynced,
        isDeleted: false,
        updatedAt: DateTime.utc(2026, 5, 1),
      );
    }

    testWidgets(
      'displays title, mono priority code, and flat checkbox',
      (tester) async {
        await tester.pumpWidget(
          wrapWithApp(
            TaskCard(
              task: buildTask(priority: TaskPriority.high),
              onToggleComplete: () {},
              onTap: () {},
              onDelete: () {},
            ),
          ),
        );

        expect(find.text('Prepare release notes'), findsOneWidget);
        expect(find.text('P1'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('task-checkbox-task-1')),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.check_rounded), findsNothing);
      },
    );

    testWidgets('shows checkmark and strikethrough when completed', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrapWithApp(
          TaskCard(
            task: buildTask(isCompleted: true, priority: TaskPriority.low),
            onToggleComplete: () {},
            onTap: () {},
            onDelete: () {},
          ),
        ),
      );

      expect(find.text('P3'), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      final titleText = tester.widget<Text>(
        find.text('Prepare release notes'),
      );
      expect(titleText.style?.decoration, TextDecoration.lineThrough);
    });

    testWidgets('invokes onToggleComplete and onTap callbacks', (
      tester,
    ) async {
      var toggleCount = 0;
      var tapCount = 0;

      await tester.pumpWidget(
        wrapWithApp(
          TaskCard(
            task: buildTask(),
            onToggleComplete: () => toggleCount++,
            onTap: () => tapCount++,
            onDelete: () {},
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('task-checkbox-task-1')));
      await tester.pump();
      expect(toggleCount, 1);

      await tester.tap(find.text('Prepare release notes'));
      await tester.pump();
      expect(tapCount, 1);
    });
  });

  group('SyncStatusBanner', () {
    testWidgets('displays offline message when !isOnline', (tester) async {
      await tester.pumpWidget(
        wrapWithApp(
          const SyncStatusBanner(syncState: SyncState(isOnline: false)),
        ),
      );

      expect(find.text('Offline Mode — Changes saved locally'), findsOneWidget);
    });

    testWidgets(
      'displays syncing message and LinearProgressIndicator when SyncStatus.syncing',
      (tester) async {
        await tester.pumpWidget(
          wrapWithApp(
            const SyncStatusBanner(
              syncState: SyncState(isOnline: true, status: SyncStatus.syncing),
            ),
          ),
        );

        expect(find.text('Syncing pending changes...'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
      },
    );

    testWidgets(
      'displays Retry button when SyncStatus.error and onRetry != null',
      (tester) async {
        var retryTapped = false;

        await tester.pumpWidget(
          wrapWithApp(
            SyncStatusBanner(
              syncState: const SyncState(
                isOnline: true,
                status: SyncStatus.error,
                errorMessage: 'Sync failed. Will retry when online.',
              ),
              onRetry: () => retryTapped = true,
            ),
          ),
        );

        expect(find.text('Retry'), findsOneWidget);
        await tester.tap(find.text('Retry'));
        await tester.pump();
        expect(retryTapped, isTrue);
      },
    );

    testWidgets('displays All changes synced when idle and online', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrapWithApp(
          const SyncStatusBanner(
            syncState: SyncState(isOnline: true, status: SyncStatus.idle),
          ),
        ),
      );

      expect(find.text('All changes synced'), findsNothing);
      expect(find.byKey(const ValueKey('synced')), findsOneWidget);
    });

    testWidgets(
      'displays local mode message and invokes onSignIn when isAuthenticated is false',
      (tester) async {
        var signInTapped = false;

        await tester.pumpWidget(
          wrapWithApp(
            SyncStatusBanner(
              syncState: const SyncState(
                isOnline: true,
                isAuthenticated: false,
                status: SyncStatus.idle,
              ),
              onSignIn: () => signInTapped = true,
            ),
          ),
        );

        expect(find.text('Local mode — Sign in to cloud sync'), findsOneWidget);
        expect(find.text('Sign in'), findsOneWidget);

        await tester.tap(find.text('Sign in'));
        await tester.pump();
        expect(signInTapped, isTrue);
      },
    );
  });

  group('CalendarAgendaView (sliver)', () {
    testWidgets('renders day strip and tasks inside a CustomScrollView', (
      tester,
    ) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day, 9);
      final task = TaskEntity(
        id: 'agenda-1',
        title: 'Agenda today task',
        dueDate: today,
        updatedAt: today,
      );

      await tester.pumpWidget(
        wrapWithApp(
          CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: CalendarAgendaView(
                  tasks: [task],
                  onToggleComplete: (_) {},
                  onTapTask: (_) {},
                  onDeleteTask: (_) {},
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Agenda today task'), findsOneWidget);
      expect(find.textContaining('Unscheduled (0)'), findsWidgets);
    });
  });
}
