import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/features/settings/presentation/pages/settings_page.dart';

void main() {
  Widget buildSubject({
    ThemeMode themeMode = ThemeMode.dark,
    ValueChanged<ThemeMode>? onThemeChanged,
    int weekStartDay = DateTime.monday,
    ValueChanged<int>? onWeekStartChanged,
    bool morningNudgeEnabled = true,
    ValueChanged<bool>? onMorningNudgeChanged,
    bool eveningNudgeEnabled = false,
    ValueChanged<bool>? onEveningNudgeChanged,
    bool taskRemindersEnabled = true,
    ValueChanged<bool>? onTaskRemindersChanged,
    bool quietHoursEnabled = false,
    ValueChanged<bool>? onQuietHoursChanged,
    String quietHoursRangeLabel = '22:00 – 07:00',
    VoidCallback? onPickQuietHours,
    VoidCallback? onOpenOptionalModules,
    VoidCallback? onOpenFocusHistory,
    VoidCallback? onOpenBackupRestore,
    VoidCallback? onOpenSyncSummary,
    VoidCallback? onShowWelcomeCards,
    String? accountEmail = 'dev@syncpulse.app',
    int pendingSyncCount = 0,
    VoidCallback? onSignOut,
    VoidCallback? onDeleteAccount,
  }) {
    return MaterialApp(
      theme: ThemeData.light(useMaterial3: true),
      darkTheme: ThemeData.dark(useMaterial3: true),
      themeMode: themeMode,
      home: SettingsPage(
        themeMode: themeMode,
        onThemeChanged: onThemeChanged ?? (_) {},
        weekStartDay: weekStartDay,
        onWeekStartChanged: onWeekStartChanged ?? (_) {},
        morningNudgeEnabled: morningNudgeEnabled,
        onMorningNudgeChanged: onMorningNudgeChanged ?? (_) {},
        eveningNudgeEnabled: eveningNudgeEnabled,
        onEveningNudgeChanged: onEveningNudgeChanged ?? (_) {},
        taskRemindersEnabled: taskRemindersEnabled,
        onTaskRemindersChanged: onTaskRemindersChanged ?? (_) {},
        quietHoursEnabled: quietHoursEnabled,
        onQuietHoursChanged: onQuietHoursChanged ?? (_) {},
        quietHoursRangeLabel: quietHoursRangeLabel,
        onPickQuietHours: onPickQuietHours,
        onOpenOptionalModules: onOpenOptionalModules,
        onOpenFocusHistory: onOpenFocusHistory,
        onOpenBackupRestore: onOpenBackupRestore,
        onOpenSyncSummary: onOpenSyncSummary,
        onShowWelcomeCards: onShowWelcomeCards,
        accountEmail: accountEmail,
        pendingSyncCount: pendingSyncCount,
        onSignOut: onSignOut,
        onDeleteAccount: onDeleteAccount,
      ),
    );
  }

  test('exposes stable app_settings keys', () {
    expect(SettingsPage.weekStartKey, 'settings.week_start');
    expect(SettingsPage.morningNudgeKey, 'settings.notif.morning');
    expect(SettingsPage.eveningNudgeKey, 'settings.notif.evening');
    expect(SettingsPage.taskRemindersKey, 'settings.notif.tasks');
    expect(SettingsPage.quietHoursEnabledKey, 'settings.notif.quiet_enabled');
    expect(SettingsPage.quietHoursStartKey, 'settings.notif.quiet_start');
    expect(SettingsPage.quietHoursEndKey, 'settings.notif.quiet_end');
    expect(SettingsPage.onboardingCompletedKey, 'onboarding.completed');
  });

  testWidgets('forwards theme selection callback', (tester) async {
    ThemeMode? selected;
    await tester.pumpWidget(
      buildSubject(
        themeMode: ThemeMode.system,
        onThemeChanged: (mode) => selected = mode,
      ),
    );

    await tester.tap(find.text('Light'));
    await tester.pump();
    expect(selected, ThemeMode.light);

    await tester.tap(find.text('Dark'));
    await tester.pump();
    expect(selected, ThemeMode.dark);
  });

  testWidgets('forwards week start toggle for Sat, Sun, and Mon', (
    tester,
  ) async {
    int? selected;
    await tester.pumpWidget(
      buildSubject(
        weekStartDay: DateTime.monday,
        onWeekStartChanged: (day) => selected = day,
      ),
    );

    await tester.tap(find.text('Sat'));
    await tester.pump();
    expect(selected, DateTime.saturday);

    await tester.tap(find.text('Sun'));
    await tester.pump();
    expect(selected, DateTime.sunday);

    await tester.tap(find.text('Mon'));
    await tester.pump();
    expect(selected, DateTime.monday);
  });

  testWidgets('forwards notification and quiet hours toggles', (tester) async {
    bool? morning;
    bool? evening;
    bool? tasks;
    bool? quiet;

    await tester.pumpWidget(
      buildSubject(
        morningNudgeEnabled: true,
        onMorningNudgeChanged: (v) => morning = v,
        eveningNudgeEnabled: false,
        onEveningNudgeChanged: (v) => evening = v,
        taskRemindersEnabled: true,
        onTaskRemindersChanged: (v) => tasks = v,
        quietHoursEnabled: false,
        onQuietHoursChanged: (v) => quiet = v,
      ),
    );

    await tester.tap(find.byKey(const ValueKey(SettingsPage.morningNudgeKey)));
    await tester.tap(find.byKey(const ValueKey(SettingsPage.eveningNudgeKey)));
    await tester.tap(find.byKey(const ValueKey(SettingsPage.taskRemindersKey)));
    final quietSwitch = find.byKey(
      const ValueKey(SettingsPage.quietHoursEnabledKey),
    );
    await tester.ensureVisible(quietSwitch);
    await tester.pumpAndSettle();
    await tester.tap(quietSwitch);
    await tester.pump();

    expect(morning, isFalse);
    expect(evening, isTrue);
    expect(tasks, isFalse);
    expect(quiet, isTrue);
  });

  testWidgets('shows unsynced warning dialog on sign out when pending > 0', (
    tester,
  ) async {
    var signedOut = false;

    await tester.pumpWidget(
      buildSubject(
        pendingSyncCount: 3,
        onSignOut: () => signedOut = true,
      ),
    );

    await tester.scrollUntilVisible(
      find.text('Sign Out'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Sign Out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();

    expect(find.text('Unsynced Changes'), findsOneWidget);
    expect(
      find.text(
        'You have 3 unsynced changes that may be lost if you sign out now. Sign out anyway?',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(signedOut, isFalse);

    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign Out Anyway'));
    await tester.pumpAndSettle();
    expect(signedOut, isTrue);
  });

  testWidgets('requires two-step confirmation before deleting account', (
    tester,
  ) async {
    var deleted = false;

    await tester.pumpWidget(
      buildSubject(
        onDeleteAccount: () => deleted = true,
      ),
    );

    await tester.scrollUntilVisible(
      find.text('Delete Account'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Delete Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Account'));
    await tester.pumpAndSettle();

    // Step 1 warning dialog
    expect(find.text('Delete Account?'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Step 2 final confirmation dialog
    expect(find.text('Final Confirmation'), findsOneWidget);
    final confirmButton = find.widgetWithText(FilledButton, 'Confirm Delete');
    expect(tester.widget<FilledButton>(confirmButton).onPressed, isNull);

    await tester.enterText(
      find.byKey(const ValueKey('settings.delete_confirm_input')),
      'DELETE',
    );
    await tester.pump();
    expect(tester.widget<FilledButton>(confirmButton).onPressed, isNotNull);

    await tester.tap(confirmButton);
    await tester.pumpAndSettle();
    expect(deleted, isTrue);
  });
}
