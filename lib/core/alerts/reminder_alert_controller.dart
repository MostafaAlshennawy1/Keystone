import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../features/tasks/domain/entities/task_entity.dart';
import '../../features/tasks/domain/repositories/task_repository.dart';
import '../sound/keystone_sound_service.dart';
import '../sound/keystone_sound_types.dart';
import '../time/clock.dart';

/// Polls for due scheduled task reminders and exposes the active in-app alert.
class ReminderAlertController {
  ReminderAlertController({
    required TaskRepository taskRepository,
    required KeystoneSoundService soundService,
    Clock clock = const SystemClock(),
    this.pollInterval = const Duration(seconds: 30),
    this.onTaskCompleted,
  })  : _taskRepository = taskRepository,
        _soundService = soundService,
        _clock = clock;

  final TaskRepository _taskRepository;
  final KeystoneSoundService _soundService;
  final Clock _clock;
  final Duration pollInterval;
  final Future<void> Function(TaskEntity task)? onTaskCompleted;

  /// Currently displayed reminder task, or `null` when idle.
  final ValueNotifier<TaskEntity?> activeAlert = ValueNotifier<TaskEntity?>(
    null,
  );

  final Set<String> _shownTaskIds = <String>{};
  final Map<String, DateTime> _snoozedUntil = <String, DateTime>{};
  Timer? _timer;
  bool _checking = false;
  bool _disposed = false;

  /// Begins periodic checking for due task reminders.
  void start() {
    if (_disposed || _timer != null) return;
    unawaited(checkDueReminders());
    _timer = Timer.periodic(pollInterval, (_) {
      unawaited(checkDueReminders());
    });
  }

  /// Stops periodic checking without clearing session deduplication state.
  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Checks tasks for any unshown due reminder and triggers an alert if found.
  Future<void> checkDueReminders() async {
    if (_disposed || _checking || activeAlert.value != null) return;
    if (!_soundService.taskAlertsEnabled) return;

    _checking = true;
    try {
      final result = await _taskRepository.getTasks();
      final tasks = result.tasks;
      if (tasks == null || tasks.isEmpty || _disposed) return;

      final now = _clock.now();
      final staleCutoff = now.subtract(const Duration(hours: 12));

      TaskEntity? candidate;
      for (final task in tasks) {
        if (task.isDeleted || task.isCompleted) continue;
        final due = task.dueDate;
        final reminderMinutes = task.reminderMinutes;
        if (due == null || reminderMinutes == null) continue;

        final triggerAt = due.subtract(Duration(minutes: reminderMinutes));
        if (triggerAt.isAfter(now)) continue;
        if (triggerAt.isBefore(staleCutoff)) continue;

        final snoozeExpiry = _snoozedUntil[task.id];
        if (snoozeExpiry != null && snoozeExpiry.isAfter(now)) continue;
        if (_shownTaskIds.contains(task.id)) continue;

        candidate = task;
        break;
      }

      if (candidate == null || _disposed) return;

      _shownTaskIds.add(candidate.id);
      _snoozedUntil.remove(candidate.id);
      activeAlert.value = candidate;
      unawaited(_soundService.playCue(KeystoneCue.reminderChime));
    } catch (_) {
      // Keep polling resilient even if a transient storage read fails.
    } finally {
      _checking = false;
    }
  }

  /// Marks the active reminder task complete and closes the banner.
  Future<void> markDone() async {
    final task = activeAlert.value;
    if (task == null) return;
    activeAlert.value = null;
    try {
      await _taskRepository.toggleComplete(task.id);
      await _soundService.playCue(KeystoneCue.taskDone);
      await onTaskCompleted?.call(task);
    } catch (_) {}
  }

  /// Snoozes the active reminder for 10 minutes and closes the banner.
  void snooze10m() {
    final task = activeAlert.value;
    if (task == null) return;
    _shownTaskIds.remove(task.id);
    _snoozedUntil[task.id] = _clock.now().add(const Duration(minutes: 10));
    activeAlert.value = null;
  }

  /// Dismisses the active reminder for the rest of the current session.
  void dismiss() {
    final task = activeAlert.value;
    if (task == null) return;
    _shownTaskIds.add(task.id);
    activeAlert.value = null;
  }

  /// Stops polling and releases resources.
  void dispose() {
    _disposed = true;
    stop();
    activeAlert.dispose();
  }
}
