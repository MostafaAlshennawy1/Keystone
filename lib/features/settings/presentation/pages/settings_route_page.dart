import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/local_database.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/services/backup_coordinator.dart';
import '../../../../core/services/backup_file_io.dart';
import '../../../../core/services/backup_v3_service.dart';
import '../../../../core/services/home_widget_service.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/sound/keystone_sound_service.dart';
import '../../../../core/sound/keystone_sound_types.dart';
import '../../../../core/theme/theme_cubit.dart';
import '../../../auth/presentation/cubit/auth_cubit.dart';
import '../../../auth/presentation/widgets/sign_out_confirm_dialog.dart';
import '../../../auth/presentation/cubit/auth_state.dart';
import '../../../export/domain/keystone_exporter.dart';
import '../../../focus/domain/repositories/focus_repository.dart';
import '../../../focus/presentation/cubit/focus_cubit.dart';
import '../../../plan/presentation/cubit/daily_plan_cubit.dart';
import '../../../tasks/presentation/cubit/sync_cubit.dart';
import '../../../tasks/presentation/cubit/tasks_cubit.dart';
import '../../../tasks/presentation/cubit/tasks_state.dart';
import '../../../tasks/presentation/widgets/backup_restore_sheet.dart';
import '../../../tasks/presentation/widgets/sync_summary_sheet.dart';
import '../../../unlocks/presentation/cubit/unlocks_cubit.dart';
import '../../../unlocks/presentation/cubit/unlocks_state.dart';
import '../widgets/optional_modules_sheet.dart';
import 'settings_page.dart';

/// Stateful route wrapper binding [SettingsPage] to [LocalDatabase] settings,
/// cubits, and cross-feature navigation routes.
class SettingsRoutePage extends StatefulWidget {
  const SettingsRoutePage({super.key});

  @override
  State<SettingsRoutePage> createState() => _SettingsRoutePageState();
}

class _SettingsRoutePageState extends State<SettingsRoutePage> {
  int _weekStartDay = DateTime.monday;
  bool _morningNudge = true;
  bool _eveningNudge = true;
  bool _taskReminders = true;
  bool _quietEnabled = false;
  String _quietStart = '22:00';
  String _quietEnd = '07:00';
  KeystoneSoundPack _soundPack = KeystoneSoundPack.glyphPulse;
  KeystoneAmbient _ambient = KeystoneAmbient.off;
  double _ambientVolume = 0.25;
  double _cueVolume = 1.0;
  bool _autoStopOnPause = true;
  String _widgetTheme = 'auto';
  bool _taskAlertChimes = true;

  LocalDatabase? get _db =>
      sl.isRegistered<LocalDatabase>() ? sl<LocalDatabase>() : null;

  KeystoneSoundService? get _sound =>
      sl.isRegistered<KeystoneSoundService>()
          ? sl<KeystoneSoundService>()
          : null;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final db = _db;
    if (db == null) return;
    final weekStartRaw = await db.getSetting(SettingsPage.weekStartKey);
    final morningRaw = await db.getSetting(SettingsPage.morningNudgeKey);
    final eveningRaw = await db.getSetting(SettingsPage.eveningNudgeKey);
    final tasksRaw = await db.getSetting(SettingsPage.taskRemindersKey);
    final quietRaw = await db.getSetting(SettingsPage.quietHoursEnabledKey);
    final qStart = await db.getSetting(SettingsPage.quietHoursStartKey);
    final qEnd = await db.getSetting(SettingsPage.quietHoursEndKey);
    final widgetThemeRaw = await db.getSetting('widget.theme');
    final sound = _sound;
    if (sound != null) {
      await sound.init();
    }
    if (!mounted) return;
    setState(() {
      _weekStartDay = int.tryParse(weekStartRaw ?? '') ?? DateTime.monday;
      _morningNudge = morningRaw != 'false';
      _eveningNudge = eveningRaw != 'false';
      _taskReminders = tasksRaw != 'false';
      _quietEnabled = quietRaw == 'true';
      if (qStart != null && qStart.isNotEmpty) _quietStart = qStart;
      if (qEnd != null && qEnd.isNotEmpty) _quietEnd = qEnd;
      if (widgetThemeRaw != null && widgetThemeRaw.isNotEmpty) {
        _widgetTheme = widgetThemeRaw;
      }
      if (sound != null) {
        _soundPack = sound.pack;
        _ambient = sound.ambient;
        _ambientVolume = sound.ambientVolume;
        _cueVolume = sound.cueVolume;
        _autoStopOnPause = sound.autoStopOnPause;
        _taskAlertChimes = sound.taskAlertsEnabled;
      }
    });
  }

  Future<void> _openExportSheet() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Markdown Report (Obsidian / Notion)'),
              onTap: () => Navigator.of(ctx).pop('md'),
            ),
            ListTile(
              leading: const Icon(Icons.table_chart_outlined),
              title: const Text('Tasks CSV (with Subtasks & Notes)'),
              onTap: () => Navigator.of(ctx).pop('tasks_csv'),
            ),
            ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: const Text('Focus Sessions CSV (with Reflections)'),
              onTap: () => Navigator.of(ctx).pop('focus_csv'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    final tasksState = context.read<TasksCubit>().state;
    final tasks = tasksState is TasksLoaded ? tasksState.allTasks : const [];
    final sessionsRes = sl.isRegistered<FocusRepository>()
        ? await sl<FocusRepository>().getAllSessions()
        : null;
    final sessions = sessionsRes?.value ?? const [];

    final (filename, content) = switch (choice) {
      'tasks_csv' => (
        'keystone-tasks.csv',
        KeystoneExporter.exportTasksCsv(tasks.cast()),
      ),
      'focus_csv' => (
        'keystone-focus.csv',
        KeystoneExporter.exportFocusSessionsCsv(sessions),
      ),
      _ => (
        'keystone-report.md',
        KeystoneExporter.exportMarkdownReport(
          title: 'Keystone Report',
          tasks: tasks.cast(),
          sessions: sessions,
        ),
      ),
    };
    try {
      await saveBackupJsonFile(fileName: filename, content: content);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Exported $filename')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    }
  }

  Future<void> _rescheduleNudges() async {
    if (!sl.isRegistered<NotificationService>()) return;
    // Item 35: also respects settings.notif.tasks so toggling task reminders
    // off clears scheduled task reminders immediately without waiting for restart.
    await sl<NotificationService>().rescheduleDailyNudgesFromSettings();
  }

  Future<void> _setBool(String key, bool value, void Function() update) async {
    setState(update);
    await _db?.setSetting(key, value ? 'true' : 'false');
    await _rescheduleNudges();
  }

  Future<void> _pickQuietHours() async {
    final startParts = _quietStart.split(':');
    final initialStart = TimeOfDay(
      hour: int.tryParse(startParts.first) ?? 22,
      minute: startParts.length > 1 ? (int.tryParse(startParts[1]) ?? 0) : 0,
    );
    final pickedStart = await showTimePicker(
      context: context,
      initialTime: initialStart,
      helpText: 'Quiet hours start',
    );
    if (pickedStart == null || !mounted) return;

    final endParts = _quietEnd.split(':');
    final initialEnd = TimeOfDay(
      hour: int.tryParse(endParts.first) ?? 7,
      minute: endParts.length > 1 ? (int.tryParse(endParts[1]) ?? 0) : 0,
    );
    final pickedEnd = await showTimePicker(
      context: context,
      initialTime: initialEnd,
      helpText: 'Quiet hours end',
    );
    if (pickedEnd == null || !mounted) return;

    String fmt(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

    final startStr = fmt(pickedStart);
    final endStr = fmt(pickedEnd);
    // Item 48: reject identical start and end times so quiet hours cannot
    // silently disable itself.
    if (startStr == endStr) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Quiet hours start and end times cannot be the same.',
          ),
        ),
      );
      return;
    }
    setState(() {
      _quietStart = startStr;
      _quietEnd = endStr;
    });
    await _db?.setSetting(SettingsPage.quietHoursStartKey, startStr);
    await _db?.setSetting(SettingsPage.quietHoursEndKey, endStr);
    await _rescheduleNudges();
  }

  Future<void> _openOptionalModules() async {
    final db = _db;
    final saved = await db?.getSetting(
      OptionalModulesSheet.codeforcesEnabledKey,
    );
    var enabled = saved == 'true';
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) => OptionalModulesSheet(
          isCodeforcesEnabled: enabled,
          onToggleCodeforces: (next) async {
            setSheetState(() => enabled = next);
            await db?.setSetting(
              OptionalModulesSheet.codeforcesEnabledKey,
              next ? 'true' : 'false',
            );
          },
          onOpenCodeforces: () {
            Navigator.of(sheetCtx).pop();
            context.push(AppRoutes.codeforces);
          },
        ),
      ),
    );
  }

  Future<void> _openBackupRestore() async {
    final db = _db;
    if (db == null) return;
    final coordinator = sl.isRegistered<BackupCoordinator>()
        ? sl<BackupCoordinator>()
        : BackupCoordinator(localDatabase: db);
    final tasksCubit = context.read<TasksCubit>();
    FocusCubit? focusCubit;
    DailyPlanCubit? planCubit;
    UnlocksCubit? unlocksCubit;
    try {
      focusCubit = context.read<FocusCubit>();
    } catch (_) {}
    try {
      planCubit = context.read<DailyPlanCubit>();
    } catch (_) {}
    try {
      unlocksCubit = context.read<UnlocksCubit>();
    } catch (_) {}

    await BackupRestoreSheet.show(
      context,
      onSaveBackup: () async {
        final json = await coordinator.exportAllToJson();
        final now = DateTime.now();
        final stamp =
            '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
        return saveBackupJsonFile(
          fileName: 'keystone-backup-$stamp.json',
          content: json,
        );
      },
      onRestoreBackup: (replaceMode) async {
        final raw = await pickBackupJsonFile();
        if (raw == null || raw.trim().isEmpty) return null;
        final result = await coordinator.restoreFromJson(
          raw,
          mode: replaceMode ? ImportMode.replace : ImportMode.merge,
        );
        await tasksCubit.loadTasks();
        if (focusCubit != null) await focusCubit.load();
        if (planCubit != null && tasksCubit.state is TasksLoaded) {
          await planCubit.loadForToday(
            (tasksCubit.state as TasksLoaded).allTasks,
          );
        }
        if (unlocksCubit != null) await unlocksCubit.load();
        return 'Restored ${result.totalRestored} items (${result.tasks} tasks, ${result.focusSessions} focus blocks, ${result.dailyPlan} plan slots, ${result.unlocks} unlocks).';
      },
    );
  }

  Future<void> _openSyncSummary() async {
    final syncCubit = context.read<SyncCubit>();
    final summary = await syncCubit.loadLastSummary();
    if (!mounted) return;
    await SyncSummarySheet.show(
      context,
      lastSyncedLabel: summary == null
          ? null
          : DateFormat.yMMMd().add_Hm().format(summary.completedAt.toLocal()),
      summaryText: summary?.toPlainWords() ?? 'No sync report recorded yet.',
      rows: [
        if (summary != null)
          for (final o in summary.outcomes)
            (
              label: o.label,
              pushed: o.pushed,
              pulled: o.pulled,
              error: o.error,
            ),
      ],
      onSyncNow: () => syncCubit.triggerSync(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = context.select<ThemeCubit, ThemeMode>(
      (cubit) => cubit.state,
    );
    final authState = context.watch<AuthCubit>().state;
    final accountEmail = authState is AuthAuthenticated
        ? authState.email
        : null;
    final pendingCount = context.select<TasksCubit, int>(
      (cubit) => cubit.state is TasksLoaded
          ? (cubit.state as TasksLoaded).pendingCount
          : 0,
    );
    final unlockedIds = context.select<UnlocksCubit, Set<String>>(
      (cubit) => cubit.state is UnlocksLoaded
          ? (cubit.state as UnlocksLoaded).activeUnlockIds
          : const <String>{},
    );
    final effectiveSoundGate = SettingsPage.unlockIdForSoundPack(_soundPack);
    final effectiveSoundPack =
        effectiveSoundGate != null && !unlockedIds.contains(effectiveSoundGate)
        ? KeystoneSoundPack.glyphPulse
        : _soundPack;

    return SettingsPage(
      themeMode: themeMode,
      onThemeChanged: (mode) => context.read<ThemeCubit>().setThemeMode(mode),
      weekStartDay: _weekStartDay,
      onWeekStartChanged: (day) async {
        setState(() => _weekStartDay = day);
        await _db?.setSetting(SettingsPage.weekStartKey, '$day');
      },
      morningNudgeEnabled: _morningNudge,
      onMorningNudgeChanged: (v) => _setBool(
        SettingsPage.morningNudgeKey,
        v,
        () => _morningNudge = v,
      ),
      eveningNudgeEnabled: _eveningNudge,
      onEveningNudgeChanged: (v) => _setBool(
        SettingsPage.eveningNudgeKey,
        v,
        () => _eveningNudge = v,
      ),
      taskRemindersEnabled: _taskReminders,
      onTaskRemindersChanged: (v) => _setBool(
        SettingsPage.taskRemindersKey,
        v,
        () => _taskReminders = v,
      ),
      quietHoursEnabled: _quietEnabled,
      onQuietHoursChanged: (v) => _setBool(
        SettingsPage.quietHoursEnabledKey,
        v,
        () => _quietEnabled = v,
      ),
      quietHoursRangeLabel: '$_quietStart – $_quietEnd',
      onPickQuietHours: _pickQuietHours,
      soundPack: effectiveSoundPack,
      unlockedIds: unlockedIds,
      onLockedSoundPackTap: (pack) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('${pack.displayName} is locked. Open Unlocks to get it.'),
              action: SnackBarAction(
                label: 'Unlocks',
                onPressed: () => context.push(AppRoutes.unlocks),
              ),
            ),
          );
      },
      onSoundPackChanged: (pack) async {
        setState(() => _soundPack = pack);
        await _sound?.setPack(pack);
        if (pack != KeystoneSoundPack.silent) {
          await _sound?.playCue(KeystoneCue.taskDone);
        }
      },
      onPreviewSound: () => _sound?.playCue(KeystoneCue.reminderChime),
      defaultAmbient: _ambient,
      onDefaultAmbientChanged: (mode) async {
        setState(() => _ambient = mode);
        await _sound?.setAmbient(mode);
      },
      ambientVolume: _ambientVolume,
      onAmbientVolumeChanged: (v) {
        setState(() => _ambientVolume = v);
        _sound?.setAmbientVolume(v);
      },
      cueVolume: _cueVolume,
      onCueVolumeChanged: (v) {
        setState(() => _cueVolume = v);
        _sound?.setCueVolume(v);
      },
      autoStopAmbientOnPause: _autoStopOnPause,
      onAutoStopAmbientOnPauseChanged: (v) async {
        setState(() => _autoStopOnPause = v);
        await _sound?.setAutoStopOnPause(v);
      },
      widgetTheme: _widgetTheme,
      onWidgetThemeChanged: (mode) async {
        setState(() => _widgetTheme = mode);
        await _db?.setSetting('widget.theme', mode);
        if (sl.isRegistered<HomeWidgetService>()) {
          await sl<HomeWidgetService>().updateWidgetTheme(
            theme: mode,
            accentUnlocked: unlockedIds.contains('widget.accent'),
          );
        }
      },
      onExportMarkdownCsv: _openExportSheet,
      taskAlertChimesEnabled: _taskAlertChimes,
      onTaskAlertChimesChanged: (enabled) async {
        setState(() => _taskAlertChimes = enabled);
        await _sound?.setTaskAlertsEnabled(enabled);
      },
      onOpenOptionalModules: _openOptionalModules,
      onOpenFocusHistory: () => context.push(AppRoutes.focusHistory),
      onOpenBackupRestore: _openBackupRestore,
      onOpenSyncSummary: _openSyncSummary,
      onShowWelcomeCards: () => context.push(AppRoutes.onboarding),
      accountEmail: accountEmail,
      pendingSyncCount: pendingCount,
      onSignOut: accountEmail == null
          ? null
          : () => confirmAndSignOut(context, context.read<AuthCubit>()),
      onDeleteAccount: accountEmail == null
          ? null
          : () async {
              final failure = await context.read<AuthCubit>().deleteAccount();
              if (failure != null && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Could not delete account: ${failure.message}',
                    ),
                  ),
                );
              }
            },
    );
  }
}
