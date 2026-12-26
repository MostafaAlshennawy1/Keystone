import 'dart:async';

import '../time/clock.dart';

/// Watches for local calendar day rollovers (midnight) and invokes
/// [onDayChanged] when the local `YYYY-MM-DD` date changes.
class DayRolloverController {
  DayRolloverController({
    required Clock clock,
    required void Function() onDayChanged,
  }) : _clock = clock,
       _onDayChanged = onDayChanged,
       _currentDayKey = formatLocalDay(clock.now());

  final Clock _clock;
  final void Function() _onDayChanged;

  String _currentDayKey;
  Timer? _midnightTimer;
  bool _disposed = false;

  /// Formats [dt] as a local calendar day key (`YYYY-MM-DD`).
  static String formatLocalDay(DateTime dt) {
    final local = dt.toLocal();
    final year = local.year.toString().padLeft(4, '0');
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  /// Current tracked local calendar day key (`YYYY-MM-DD`).
  String get currentDayKey => _currentDayKey;

  /// Starts watching for midnight using a single timer scheduled just past the
  /// next local midnight (`+250ms`).
  void start() {
    if (_disposed) return;
    _scheduleNextMidnight();
  }

  /// Compares the current local day from [Clock.now] against the tracked day.
  ///
  /// If the day changed, updates the tracked key, reschedules the midnight
  /// timer, invokes [onDayChanged], and returns `true`.
  bool checkAndRollOver() {
    if (_disposed) return false;
    final nextDayKey = formatLocalDay(_clock.now());
    if (nextDayKey == _currentDayKey) return false;

    _currentDayKey = nextDayKey;
    _scheduleNextMidnight();
    _onDayChanged();
    return true;
  }

  /// Cancels any scheduled midnight timer.
  void dispose() {
    _disposed = true;
    _midnightTimer?.cancel();
    _midnightTimer = null;
  }

  void _scheduleNextMidnight() {
    _midnightTimer?.cancel();
    if (_disposed) return;
    final now = _clock.now().toLocal();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    final delay =
        nextMidnight.difference(now) + const Duration(milliseconds: 250);
    _midnightTimer = Timer(delay, () {
      _midnightTimer = null;
      if (_disposed) return;
      final rolledOver = checkAndRollOver();
      if (!rolledOver) {
        _scheduleNextMidnight();
      }
    });
  }
}
