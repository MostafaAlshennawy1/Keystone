import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/core/database/local_database.dart';
import 'package:syncpulse/core/services/notification_service.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';

class _FakeSettingsDatabase extends LocalDatabase {
  _FakeSettingsDatabase(this.settings);

  final Map<String, String> settings;
  final List<String> readKeys = [];

  @override
  Future<String?> getSetting(String key) async {
    readKeys.add(key);
    return settings[key];
  }
}

void main() {
  group('isInQuietHours', () {
    test('handles overnight window (22:00–07:00)', () {
      const start = '22:00';
      const end = '07:00';

      expect(
        isInQuietHours(DateTime(2026, 12, 24, 21, 59), startHHmm: start, endHHmm: end),
        isFalse,
      );
      expect(
        isInQuietHours(DateTime(2026, 12, 24, 22, 0), startHHmm: start, endHHmm: end),
        isTrue,
      );
      expect(
        isInQuietHours(DateTime(2026, 12, 24, 23, 30), startHHmm: start, endHHmm: end),
        isTrue,
      );
      expect(
        isInQuietHours(DateTime(2026, 12, 25, 0, 0), startHHmm: start, endHHmm: end),
        isTrue,
      );
      expect(
        isInQuietHours(DateTime(2026, 12, 25, 6, 59), startHHmm: start, endHHmm: end),
        isTrue,
      );
      expect(
        isInQuietHours(DateTime(2026, 12, 25, 7, 0), startHHmm: start, endHHmm: end),
        isFalse,
      );
      expect(
        isInQuietHours(DateTime(2026, 12, 25, 12, 0), startHHmm: start, endHHmm: end),
        isFalse,
      );
    });

    test('handles same-day window (13:00–15:00)', () {
      const start = '13:00';
      const end = '15:00';

      expect(
        isInQuietHours(DateTime(2026, 12, 24, 12, 59), startHHmm: start, endHHmm: end),
        isFalse,
      );
      expect(
        isInQuietHours(DateTime(2026, 12, 24, 13, 0), startHHmm: start, endHHmm: end),
        isTrue,
      );
      expect(
        isInQuietHours(DateTime(2026, 12, 24, 14, 30), startHHmm: start, endHHmm: end),
        isTrue,
      );
      expect(
        isInQuietHours(DateTime(2026, 12, 24, 14, 59), startHHmm: start, endHHmm: end),
        isTrue,
      );
      expect(
        isInQuietHours(DateTime(2026, 12, 24, 15, 0), startHHmm: start, endHHmm: end),
        isFalse,
      );
      expect(
        isInQuietHours(DateTime(2026, 12, 24, 23, 0), startHHmm: start, endHHmm: end),
        isFalse,
      );
    });

    test('returns false when start equals end or input is invalid', () {
      expect(
        isInQuietHours(DateTime(2026, 12, 24, 10, 0), startHHmm: '08:00', endHHmm: '08:00'),
        isFalse,
      );
      expect(
        isInQuietHours(DateTime(2026, 12, 24, 10, 0), startHHmm: 'invalid', endHHmm: '07:00'),
        isFalse,
      );
    });
  });

  group('nextAllowedNotificationTime', () {
    test('returns candidate when quiet hours are disabled', () {
      final candidate = DateTime(2026, 12, 24, 23, 15);
      expect(
        nextAllowedNotificationTime(
          candidate,
          quietEnabled: false,
          startHHmm: '22:00',
          endHHmm: '07:00',
        ),
        equals(candidate),
      );
    });

    test('returns candidate when outside quiet hours', () {
      final candidate = DateTime(2026, 12, 24, 8, 30);
      expect(
        nextAllowedNotificationTime(
          candidate,
          quietEnabled: true,
          startHHmm: '22:00',
          endHHmm: '07:00',
        ),
        equals(candidate),
      );
    });

    test('shifts late-night candidate to next morning end of overnight window', () {
      final candidate = DateTime(2026, 12, 24, 22, 30);
      expect(
        nextAllowedNotificationTime(
          candidate,
          quietEnabled: true,
          startHHmm: '22:00',
          endHHmm: '07:00',
        ),
        equals(DateTime(2026, 12, 25, 7, 0)),
      );
    });

    test('shifts early-morning candidate to same-day end of overnight window', () {
      final candidate = DateTime(2026, 12, 25, 2, 15);
      expect(
        nextAllowedNotificationTime(
          candidate,
          quietEnabled: true,
          startHHmm: '22:00',
          endHHmm: '07:00',
        ),
        equals(DateTime(2026, 12, 25, 7, 0)),
      );
    });

    test('shifts candidate to end of same-day quiet window', () {
      final candidate = DateTime(2026, 12, 24, 13, 45);
      expect(
        nextAllowedNotificationTime(
          candidate,
          quietEnabled: true,
          startHHmm: '13:00',
          endHHmm: '15:00',
        ),
        equals(DateTime(2026, 12, 24, 15, 0)),
      );
    });
  });

  group('NotificationService.scheduleDailyNudges', () {
    test('completes safely without throwing in unit test environment', () async {
      final service = NotificationService();
      await expectLater(
        service.scheduleDailyNudges(
          morningEnabled: true,
          eveningEnabled: true,
          quietEnabled: true,
        ),
        completes,
      );
      await expectLater(
        service.scheduleDailyNudges(
          morningEnabled: false,
          eveningEnabled: false,
          quietEnabled: false,
        ),
        completes,
      );
    });
  });

  group('NotificationService settings integration', () {
    test('rescheduleDailyNudgesFromSettings is a safe no-op without db', () async {
      final service = NotificationService();
      await expectLater(
        service.rescheduleDailyNudgesFromSettings(),
        completes,
      );
    });

    test('rescheduleDailyNudgesFromSettings reads nudge and quiet-hours keys', () async {
      final db = _FakeSettingsDatabase({
        'settings.notif.morning': 'true',
        'settings.notif.evening': 'false',
        'settings.notif.quiet_enabled': 'true',
        'settings.notif.quiet_start': '22:00',
        'settings.notif.quiet_end': '07:00',
      });
      final service = NotificationService(localDatabase: db);

      await expectLater(
        service.rescheduleDailyNudgesFromSettings(),
        completes,
      );

      expect(db.readKeys, contains('settings.notif.morning'));
      expect(db.readKeys, contains('settings.notif.evening'));
      expect(db.readKeys, contains('settings.notif.quiet_enabled'));
      expect(db.readKeys, contains('settings.notif.quiet_start'));
      expect(db.readKeys, contains('settings.notif.quiet_end'));
    });

    test('scheduleTaskReminder respects task reminders disabled toggle', () async {
      final db = _FakeSettingsDatabase({
        'settings.notif.tasks': 'false',
      });
      final service = NotificationService(localDatabase: db);
      final futureDue = DateTime.now().add(const Duration(hours: 2));
      final task = TaskEntity(
        id: 'task-1',
        title: 'Test reminder',
        dueDate: futureDue,
        reminderMinutes: 15,
        updatedAt: DateTime.now(),
      );

      await expectLater(service.scheduleTaskReminder(task), completes);
      expect(db.readKeys, contains('settings.notif.tasks'));
      expect(db.readKeys, isNot(contains('settings.notif.quiet_enabled')));
    });

    test('scheduleTaskReminder reads quiet-hours keys when reminders enabled', () async {
      final db = _FakeSettingsDatabase({
        'settings.notif.tasks': 'true',
        'settings.notif.quiet_enabled': 'true',
        'settings.notif.quiet_start': '22:00',
        'settings.notif.quiet_end': '07:00',
      });
      final service = NotificationService(localDatabase: db);
      final futureDue = DateTime.now().add(const Duration(hours: 2));
      final task = TaskEntity(
        id: 'task-2',
        title: 'Test quiet hours reminder',
        dueDate: futureDue,
        reminderMinutes: 15,
        updatedAt: DateTime.now(),
      );

      await expectLater(service.scheduleTaskReminder(task), completes);
      expect(db.readKeys, contains('settings.notif.tasks'));
      expect(db.readKeys, contains('settings.notif.quiet_enabled'));
      expect(db.readKeys, contains('settings.notif.quiet_start'));
      expect(db.readKeys, contains('settings.notif.quiet_end'));
    });
  });
}
