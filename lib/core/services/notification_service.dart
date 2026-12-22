import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../features/tasks/domain/entities/task_entity.dart';

class NotificationService {
  NotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  // Permission prompts are requested once and memoized, instead of on every
  // schedule call (previously once per create/update/imported task).
  Future<void>? _permissionsFuture;

  // Ids with a live scheduled notification, so cancel only hits the platform
  // plugin when something was actually scheduled.
  final Set<String> _scheduledTaskIds = {};

  static const _channelId = 'syncpulse_reminders';
  static const _channelName = 'Task Reminders';
  static const _channelDesc =
      'Scheduled reminders for upcoming SyncPulse tasks';

  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    try {
      tz.initializeTimeZones();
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
    }
  }

  int _idFor(String taskId) => taskId.hashCode & 0x7FFFFFFF;

  Future<void> scheduleTaskReminder(TaskEntity task) async {
    await cancelTaskReminder(task.id);
    if (!_initialized ||
        task.isCompleted ||
        task.isDeleted ||
        task.dueDate == null ||
        task.reminderMinutes == null) {
      return;
    }

    final triggerTime = task.dueDate!.toLocal().subtract(
      Duration(minutes: task.reminderMinutes!),
    );
    if (!triggerTime.isAfter(DateTime.now())) return;

    try {
      await _ensurePermissions();

      await _plugin.zonedSchedule(
        id: _idFor(task.id),
        title: task.title,
        body: task.reminderMinutes == 0
            ? 'Due now'
            : 'Due in ${task.reminderMinutes} min',
        scheduledDate: tz.TZDateTime.from(triggerTime, tz.local),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDesc,
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
      _scheduledTaskIds.add(task.id);
    } catch (_) {
      // Gracefully ignore scheduling failures when permissions are denied.
    }
  }

  Future<void> _ensurePermissions() {
    return _permissionsFuture ??= () async {
      final androidImpl = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidImpl?.requestNotificationsPermission();

      final iosImpl = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      await iosImpl?.requestPermissions(alert: true, badge: true, sound: true);
    }();
  }

  Future<void> cancelTaskReminder(String taskId) async {
    if (!_initialized) return;
    if (!_scheduledTaskIds.remove(taskId)) return;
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
}
