import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Lightweight local notification wrapper for active and completed focus blocks.
///
/// All calls are safe no-ops on web and when the plugin has not been initialized
/// (for example in unit/widget tests or unsupported desktop environments).
class FocusNotificationService {
  FocusNotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String focusChannelId = 'keystone_focus';
  static const String focusDoneChannelId = 'keystone_focus_done_v2';
  static const int ongoingNotificationId = 9001;
  static const int completedNotificationId = 9002;

  static const String _ongoingChannelName = 'Active Focus Session';
  static const String _ongoingChannelDesc =
      'Ongoing countdown status while a Keystone focus block is running';
  static const String _doneChannelName = 'Focus Session Completed';
  static const String _doneChannelDesc =
      'Alerts when a Keystone focus block finishes';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  bool get isInitialized => _initialized;

  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    try {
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
      // Safe no-op in tests and unsupported platforms.
    }
  }

  /// Displays or updates the ongoing silent focus session notification.
  Future<void> showOngoing({
    required String title,
    required String body,
  }) async {
    if (kIsWeb || !_initialized) return;
    try {
      await _plugin.show(
        id: ongoingNotificationId,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            focusChannelId,
            _ongoingChannelName,
            channelDescription: _ongoingChannelDesc,
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            onlyAlertOnce: true,
            silent: true,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: false,
            presentSound: false,
          ),
        ),
      );
    } catch (_) {
      // Safe no-op when permissions are missing or platform is unavailable.
    }
  }

  /// Dismisses the ongoing focus session notification if present.
  Future<void> cancelOngoing() async {
    if (kIsWeb || !_initialized) return;
    try {
      await _plugin.cancel(id: ongoingNotificationId);
    } catch (_) {
      // Safe no-op.
    }
  }

  /// Shows a completion alert when a focus block finishes.
  Future<void> showCompleted({
    required String title,
    required String body,
  }) async {
    if (kIsWeb || !_initialized) return;
    try {
      await _plugin.show(
        id: completedNotificationId,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            focusDoneChannelId,
            _doneChannelName,
            channelDescription: _doneChannelDesc,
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
      );
    } catch (_) {
      // Safe no-op when permissions are missing or platform is unavailable.
    }
  }
}
