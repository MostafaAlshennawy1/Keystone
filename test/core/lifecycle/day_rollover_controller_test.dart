import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/core/lifecycle/day_rollover_controller.dart';
import 'package:syncpulse/core/time/clock.dart';

void main() {
  group('DayRolloverController', () {
    test('formatLocalDay formats local date as YYYY-MM-DD', () {
      final dt = DateTime(2026, 3, 7, 9, 4, 2);
      expect(DayRolloverController.formatLocalDay(dt), '2026-03-07');
    });

    test('checkAndRollOver returns false on same day without callback', () {
      final clock = FixedClock(DateTime(2026, 12, 26, 10, 0));
      var calls = 0;
      final controller = DayRolloverController(
        clock: clock,
        onDayChanged: () => calls++,
      );
      addTearDown(controller.dispose);

      clock.set(DateTime(2026, 12, 26, 23, 59, 59));
      expect(controller.checkAndRollOver(), isFalse);
      expect(calls, 0);
      expect(controller.currentDayKey, '2026-12-26');
    });

    test('checkAndRollOver detects midnight crossing (23:55 -> 00:05)', () {
      final clock = FixedClock(DateTime(2026, 12, 26, 23, 55));
      var calls = 0;
      final controller = DayRolloverController(
        clock: clock,
        onDayChanged: () => calls++,
      );
      addTearDown(controller.dispose);

      clock.set(DateTime(2026, 12, 27, 0, 5));
      expect(controller.checkAndRollOver(), isTrue);
      expect(calls, 1);
      expect(controller.currentDayKey, '2026-12-27');

      // Calling again on the same new day is a no-op.
      expect(controller.checkAndRollOver(), isFalse);
      expect(calls, 1);
    });

    test('timer-driven rollover fires past midnight (23:59:58 -> +3s)', () {
      fakeAsync((async) {
        final clock = FixedClock(DateTime(2026, 12, 26, 23, 59, 58));
        var calls = 0;
        final controller = DayRolloverController(
          clock: clock,
          onDayChanged: () => calls++,
        );

        controller.start();

        clock.advance(const Duration(seconds: 1));
        async.elapse(const Duration(seconds: 1));
        expect(calls, 0);

        clock.advance(const Duration(seconds: 2));
        async.elapse(const Duration(seconds: 2));
        expect(calls, 1);
        expect(controller.currentDayKey, '2026-12-27');

        controller.dispose();
      });
    });
  });
}
