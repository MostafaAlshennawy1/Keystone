import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/features/tasks/domain/task_due_time.dart';

void main() {
  group('hasExplicitTime', () {
    test('returns false for null', () {
      expect(hasExplicitTime(null), isFalse);
    });

    test('returns false for local midnight', () {
      expect(hasExplicitTime(DateTime(2026, 6, 15)), isFalse);
      expect(hasExplicitTime(DateTime(2026, 6, 15, 0, 0)), isFalse);
    });

    test('returns false when only seconds are non-zero', () {
      expect(hasExplicitTime(DateTime(2026, 6, 15, 0, 0, 30)), isFalse);
    });

    test('returns true when local hour is non-zero', () {
      expect(hasExplicitTime(DateTime(2026, 6, 15, 9, 0)), isTrue);
    });

    test('returns true when local minute is non-zero', () {
      expect(hasExplicitTime(DateTime(2026, 6, 15, 0, 15)), isTrue);
    });
  });

  group('formatDueTime', () {
    test('formats morning and afternoon times cleanly', () {
      expect(formatDueTime(DateTime(2026, 6, 15, 9, 5)), '9:05 AM');
      expect(formatDueTime(DateTime(2026, 6, 15, 14, 30)), '2:30 PM');
    });
  });

  group('formatDueLabel', () {
    final now = DateTime(2026, 6, 15, 10, 0);

    test('formats Today date-only and timed', () {
      expect(formatDueLabel(DateTime(2026, 6, 15), now: now), 'Today');
      expect(
        formatDueLabel(DateTime(2026, 6, 15, 14, 30), now: now),
        'Today · 2:30 PM',
      );
    });

    test('formats Tomorrow and Yesterday date-only and timed', () {
      expect(formatDueLabel(DateTime(2026, 6, 16), now: now), 'Tomorrow');
      expect(
        formatDueLabel(DateTime(2026, 6, 16, 9, 15), now: now),
        'Tomorrow · 9:15 AM',
      );
      expect(formatDueLabel(DateTime(2026, 6, 14), now: now), 'Yesterday');
    });

    test('formats same-year and other-year dates', () {
      expect(formatDueLabel(DateTime(2026, 12, 25), now: now), 'Dec 25');
      expect(
        formatDueLabel(DateTime(2026, 12, 25, 14, 0), now: now),
        'Dec 25 · 2:00 PM',
      );
      expect(formatDueLabel(DateTime(2027, 1, 5), now: now), 'Jan 5, 2027');
      expect(
        formatDueLabel(DateTime(2027, 1, 5, 8, 30), now: now),
        'Jan 5, 2027 · 8:30 AM',
      );
    });
  });

  group('isTaskOverdue', () {
    final now = DateTime(2026, 6, 15, 14, 30);

    test('returns false for null or completed tasks', () {
      expect(isTaskOverdue(null, isCompleted: false, now: now), isFalse);
      expect(
        isTaskOverdue(DateTime(2026, 6, 10, 9, 0), isCompleted: true, now: now),
        isFalse,
      );
      expect(
        isTaskOverdue(DateTime(2026, 6, 10), isCompleted: true, now: now),
        isFalse,
      );
    });

    test('date-only tasks are overdue only when calendar day is before today', () {
      expect(
        isTaskOverdue(DateTime(2026, 6, 14), isCompleted: false, now: now),
        isTrue,
      );
      expect(
        isTaskOverdue(DateTime(2026, 6, 15), isCompleted: false, now: now),
        isFalse,
      );
      expect(
        isTaskOverdue(DateTime(2026, 6, 16), isCompleted: false, now: now),
        isFalse,
      );
    });

    test('timed tasks compare exact local instant against now', () {
      expect(
        isTaskOverdue(
          DateTime(2026, 6, 15, 14, 29),
          isCompleted: false,
          now: now,
        ),
        isTrue,
      );
      expect(
        isTaskOverdue(
          DateTime(2026, 6, 15, 14, 30),
          isCompleted: false,
          now: now,
        ),
        isFalse,
      );
      expect(
        isTaskOverdue(
          DateTime(2026, 6, 15, 15, 0),
          isCompleted: false,
          now: now,
        ),
        isFalse,
      );
    });
  });
}
