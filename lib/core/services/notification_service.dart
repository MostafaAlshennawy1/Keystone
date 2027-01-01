import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../features/tasks/domain/entities/task_entity.dart';
import '../database/local_database.dart';

(int, int)? _parseHHmm(String hhmm) {
  final parts = hhmm.trim().split(':');
  if (parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return null;
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return (hour, minute);
}

/// Returns true when [localTime] falls within the quiet-hours window
/// `[startHHmm, endHHmm)`. Handles both same-day (e.g. `13:00`–`15:00`) and
/// overnight (e.g. `22:00`–`07:00`) windows.
bool isInQuietHours(
  DateTime localTime, {
  required String startHHmm,
  required String endHHmm,
}) {
  final start = _parseHHmm(startHHmm);
  final end = _parseHHmm(endHHmm);
  if (start == null || end == null) return false;

  final startMinutes = start.$1 * 60 + start.$2;
  final endMinutes = end.$1 * 60 + end.$2;
  if (startMinutes == endMinutes) return false;

  final currentMinutes = localTime.hour * 60 + localTime.minute;
  if (startMinutes < endMinutes) {
    // Same-day window (e.g. 13:00–15:00).
    return currentMinutes >= startMinutes && currentMinutes < endMinutes;
  } else {
    // Overnight window (e.g. 22:00–07:00).
    return currentMinutes >= startMinutes || currentMinutes < endMinutes;
  }
}

/// Returns [candidate] unchanged when quiet hours are disabled or [candidate]
/// is outside the quiet window. Otherwise advances to the end of the quiet
/// window (`endHHmm`).
DateTime nextAllowedNotificationTime(
  DateTime candidate, {
  required bool quietEnabled,
  required String startHHmm,
  required String endHHmm,
}) {
  if (!quietEnabled) return candidate;
  if (!isInQuietHours(candidate, startHHmm: startHHmm, endHHmm: endHHmm)) {
    return candidate;
  }
  final end = _parseHHmm(endHHmm);
  if (end == null) return candidate;

  final endToday = DateTime(
    candidate.year,
    candidate.month,
    candidate.day,
    end.$1,
    end.$2,
  );
  if (candidate.isBefore(endToday)) {
    return endToday;
  }
  return DateTime(
    candidate.year,
    candidate.month,
    candidate.day + 1,
    end.$1,
    end.$2,
  );
}

class NotificationService {
  NotificationService({
    FlutterLocalNotificationsPlugin? plugin,
    LocalDatabase? localDatabase,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _localDatabase = localDatabase;

  static const int morningNudgeId = 8801;
  static const int eveningNudgeId = 8802;

  final FlutterLocalNotificationsPlugin _plugin;
  final LocalDatabase? _localDatabase;
  bool _initialized = false;
  Future<void>? _initFuture;

  // Permission prompts are requested once and memoized, instead of on every
  // schedule call (previously once per create/update/imported task).
  Future<void>? _permissionsFuture;
  bool _permissionsDenied = false;

  /// Whether the user explicitly denied notification permissions.
  bool get permissionsDenied => _permissionsDenied;

  // Ids with a live scheduled notification, so cancel only hits the platform
  // plugin when something was actually scheduled.
  final Set<String> _scheduledTaskIds = {};

  static const _channelId = 'keystone_reminders_v2';
  static const _channelName = 'Task Reminders';
  static const _channelDesc =
      'Scheduled reminders with sound for upcoming Keystone tasks';
  static const _nudgesChannelId = 'keystone_nudges_v2';
  static const _nudgesChannelName = 'Daily Check-Ins';
  static const _nudgesChannelDesc =
      'Morning and evening check-in alerts with sound';

  Future<void> init() {
    if (_initialized || kIsWeb) return Future<void>.value();
    return _initFuture ??= () async {
      try {
        tz.initializeTimeZones();
        try {
          const tzChannel = MethodChannel('keystone/timezone');
          final zoneId = await tzChannel.invokeMethod<String>(
            'getLocalTimezone',
          );
          if (zoneId != null && zoneId.isNotEmpty) {
            tz.setLocalLocation(tz.getLocation(zoneId));
          }
        } catch (_) {
          // Keep default tz.local in unit tests / unsupported hosts.
        }
        const settings = InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        );
        await _plugin.initialize(settings: settings);
        _initialized = true;
      } catch (_) {
        // Safe no-op in unit tests / unsupported platforms.
      } finally {
        _initFuture = null;
      }
    }();
  }

  int _idFor(String taskId) {
    // Deterministic 31-bit FNV-1a hash (stable across restarts and builds,
    // unlike String.hashCode).
    var hash = 0x811c9dc5;
    for (final unit in taskId.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash & 0x7FFFFFFF;
  }

  Future<void> scheduleTaskReminder(TaskEntity task) async {
    if (kIsWeb) return;
    if (!_initialized) {
      await init();
    }
    await cancelTaskReminder(task.id);
    if (task.isCompleted ||
        task.isDeleted ||
        task.dueDate == null ||
        task.reminderMinutes == null) {
      return;
    }

    var quietEnabled = false;
    var quietStart = '22:00';
    var quietEnd = '07:00';
    if (_localDatabase != null) {
      try {
        final tasksEnabled = await _localDatabase.getSetting(
          'settings.notif.tasks',
        );
        if (tasksEnabled == 'false') {
          return;
        }
        quietEnabled =
            await _localDatabase.getSetting('settings.notif.quiet_enabled') ==
            'true';
        quietStart =
            await _localDatabase.getSetting('settings.notif.quiet_start') ??
            '22:00';
        quietEnd =
            await _localDatabase.getSetting('settings.notif.quiet_end') ??
            '07:00';
      } catch (_) {
        // Proceed with defaults if settings lookup fails.
      }
    }

    final localDue = task.dueDate!.toLocal();
    final baseDue = (localDue.hour == 0 && localDue.minute == 0)
        ? DateTime(localDue.year, localDue.month, localDue.day, 9)
        : localDue;
    final triggerTime = baseDue.subtract(
      Duration(minutes: task.reminderMinutes!),
    );
    final adjustedTrigger = nextAllowedNotificationTime(
      triggerTime,
      quietEnabled: quietEnabled,
      startHHmm: quietStart,
      endHHmm: quietEnd,
    );
    if (!adjustedTrigger.isAfter(DateTime.now())) return;
    if (!_initialized) return;

    try {
      await _ensurePermissions();

      await _plugin.zonedSchedule(
        id: _idFor(task.id),
        title: task.title,
        body: task.reminderMinutes == 0
            ? 'Due now'
            : 'Due in ${task.reminderMinutes} min',
        scheduledDate: tz.TZDateTime.from(adjustedTrigger, tz.local),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDesc,
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            enableVibration: true,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentSound: true,
            presentBadge: true,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
      _scheduledTaskIds.add(task.id);
    } catch (_) {
      // Gracefully ignore scheduling failures when permissions are denied.
    }
  }

  Future<void> _ensurePermissions() {
    if (_permissionsFuture != null) return _permissionsFuture!;
    late final Future<void> future;
    future = () async {
      try {
        final androidImpl = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final androidGranted = await androidImpl
            ?.requestNotificationsPermission();

        final iosImpl = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final iosGranted = await iosImpl?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );

        if (androidGranted == false || iosGranted == false) {
          _permissionsDenied = true;
          // Do not cache denials forever so re-granting in Settings works.
          _permissionsFuture = null;
        } else if (androidGranted == true || iosGranted == true) {
          _permissionsDenied = false;
        } else {
          _permissionsFuture = null;
        }
      } catch (_) {
        // Clear cached future on transient failure so subsequent calls retry.
        _permissionsFuture = null;
      }
    }();
    _permissionsFuture = future;
    return future;
  }

  Future<void> cancelTaskReminder(String taskId) async {
    _scheduledTaskIds.remove(taskId);
    if (kIsWeb) return;
    if (!_initialized) {
      await init();
    }
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: _idFor(taskId));
    } catch (_) {}
  }

  Future<void> cancelAll() async {
    _scheduledTaskIds.clear();
    if (kIsWeb) return;
    try {
      if (!_initialized) {
        await init();
      }
      await _plugin.cancelAll();
    } catch (_) {}
  }

  /// Reads notification and quiet-hours settings from [LocalDatabase] and
  /// reschedules daily morning and evening nudges. Safe no-op on web, when no
  /// database was injected, or in unit tests.
  Future<void> rescheduleDailyNudgesFromSettings() async {
    if (kIsWeb || _localDatabase == null) return;
    await init();
    try {
      final morningRaw = await _localDatabase.getSetting(
        'settings.notif.morning',
      );
      final eveningRaw = await _localDatabase.getSetting(
        'settings.notif.evening',
      );
      final quietEnabledRaw = await _localDatabase.getSetting(
        'settings.notif.quiet_enabled',
      );
      final quietStart =
          await _localDatabase.getSetting('settings.notif.quiet_start') ??
          '22:00';
      final quietEnd =
          await _localDatabase.getSetting('settings.notif.quiet_end') ??
          '07:00';
      final tasksRaw = await _localDatabase.getSetting('settings.notif.tasks');
      if (tasksRaw == 'false') {
        _scheduledTaskIds.clear();
        await _plugin.cancelAll();
      }

      await scheduleDailyNudges(
        morningEnabled: morningRaw != 'false',
        eveningEnabled: eveningRaw != 'false',
        quietEnabled: quietEnabledRaw == 'true',
        quietStart: quietStart,
        quietEnd: quietEnd,
      );
    } catch (_) {
      // Safe no-op in unit tests / unsupported platforms.
    }
  }

  /// Schedules or cancels daily morning (8801) and evening (8802) nudge
  /// notifications, deferring any trigger that falls inside quiet hours.
  /// Safe no-op on web and in unit tests.
  Future<void> scheduleDailyNudges({
    required bool morningEnabled,
    required bool eveningEnabled,
    required bool quietEnabled,
    String quietStart = '22:00',
    String quietEnd = '07:00',
    int morningHour = 8,
    int eveningHour = 21,
    String? morningBody,
    String? eveningBody,
  }) async {
    if (kIsWeb) return;
    try {
      if (!_initialized) {
        await init();
      }
      if (!_initialized) return;

      await _scheduleOrCancelNudge(
        id: morningNudgeId,
        enabled: morningEnabled,
        hour: morningHour,
        title: 'Good morning',
        body: morningBody ?? 'Review your top priorities for today.',
        quietEnabled: quietEnabled,
        quietStart: quietStart,
        quietEnd: quietEnd,
      );

      await _scheduleOrCancelNudge(
        id: eveningNudgeId,
        enabled: eveningEnabled,
        hour: eveningHour,
        title: 'Evening check-in',
        body: eveningBody ?? 'Wrap up today and plan tomorrow.',
        quietEnabled: quietEnabled,
        quietStart: quietStart,
        quietEnd: quietEnd,
      );
    } catch (_) {
      // Safe no-op in unit tests / unsupported platforms / denied permissions.
    }
  }

  Future<void> _scheduleOrCancelNudge({
    required int id,
    required bool enabled,
    required int hour,
    required String title,
    required String body,
    required bool quietEnabled,
    required String quietStart,
    required String quietEnd,
  }) async {
    if (!enabled) {
      await _plugin.cancel(id: id);
      return;
    }

    final now = DateTime.now();
    var candidate = DateTime(now.year, now.month, now.day, hour);
    if (!candidate.isAfter(now)) {
      candidate = DateTime(now.year, now.month, now.day + 1, hour);
    }
    final allowed = nextAllowedNotificationTime(
      candidate,
      quietEnabled: quietEnabled,
      startHHmm: quietStart,
      endHHmm: quietEnd,
    );

    await _plugin.cancel(id: id);
    await _ensurePermissions();
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(allowed, tz.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _nudgesChannelId,
          _nudgesChannelName,
          channelDescription: _nudgesChannelDesc,
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
          presentBadge: true,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }
}
