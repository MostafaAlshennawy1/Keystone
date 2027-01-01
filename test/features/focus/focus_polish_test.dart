import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/core/services/focus_notification_service.dart';
import 'package:syncpulse/features/focus/presentation/cubit/focus_cubit.dart';
import 'package:syncpulse/features/focus/presentation/cubit/focus_state.dart';
import 'package:syncpulse/features/focus/presentation/pages/focus_screen_page.dart';

class _MockFocusCubit extends MockCubit<FocusState> implements FocusCubit {}

void main() {
  group('FocusNotificationService', () {
    test('exposes expected channel and notification id constants', () {
      expect(FocusNotificationService.focusChannelId, 'keystone_focus');
      expect(
        FocusNotificationService.focusDoneChannelId,
        'keystone_focus_done_v2',
      );
      expect(FocusNotificationService.ongoingNotificationId, 9001);
    });

    test('show/cancel calls are safe no-ops when uninitialized', () async {
      final service = FocusNotificationService();
      expect(service.isInitialized, isFalse);

      await expectLater(
        service.showOngoing(title: 'Focus', body: '49:59 remaining'),
        completes,
      );
      await expectLater(service.cancelOngoing(), completes);
      await expectLater(
        service.showCompleted(title: 'Done', body: 'Block finished'),
        completes,
      );
    });
  });

  group('FocusScreenPage theme persistence callbacks', () {
    late _MockFocusCubit cubit;

    setUp(() {
      cubit = _MockFocusCubit();
      whenListen<FocusState>(
        cubit,
        const Stream<FocusState>.empty(),
        initialState: const FocusIdle(),
      );
    });

    testWidgets('restores saved theme from loadSavedTheme callback', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<FocusCubit>.value(
            value: cubit,
            child: FocusScreenPage(loadSavedTheme: () async => 'vice'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('VICE'), findsOneWidget);
    });

    testWidgets('selecting a theme pill calls onThemeChanged and saveTheme', (
      tester,
    ) async {
      final changed = <String>[];
      final saved = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<FocusCubit>.value(
            value: cubit,
            child: FocusScreenPage(
              initialThemeId: 'pomodoro',
              onThemeChanged: changed.add,
              saveTheme: (themeId) async => saved.add(themeId),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap screen to reveal theme switcher pills.
      await tester.tapAt(const Offset(400, 300));
      await tester.pumpAndSettle();

      expect(find.text('Cyberpunk'), findsOneWidget);
      await tester.tap(find.text('Cyberpunk'));
      await tester.pumpAndSettle();

      expect(changed, ['cyberpunk']);
      expect(saved, ['cyberpunk']);
      expect(find.text('CYBERPUNK'), findsOneWidget);
    });
  });
}
