import 'package:equatable/equatable.dart';

/// Raw per-day activity aggregates derived from stored local rows.
class DailyActivityInput extends Equatable {
  const DailyActivityInput({
    required this.day,
    this.focusMinutes = 0,
    this.completedFocusBlocks = 0,
    this.completedContestBlocks = 0,
    this.solveRatings = const <int?>[],
    this.tasksDone = 0,
  });

  final String day;
  final int focusMinutes;
  final int completedFocusBlocks;
  final int completedContestBlocks;
  final List<int?> solveRatings;
  final int tasksDone;

  @override
  List<Object?> get props => [
    day,
    focusMinutes,
    completedFocusBlocks,
    completedContestBlocks,
    solveRatings,
    tasksDone,
  ];
}

/// Computed daily progress snapshot matching the `daily_stats` schema.
class DailyStatsRecord extends Equatable {
  const DailyStatsRecord({
    required this.day,
    required this.focusMinutes,
    required this.solves,
    required this.tasksDone,
    required this.points,
    required this.rating,
    required this.isWorkDay,
    required this.froze,
  });

  final String day;
  final int focusMinutes;
  final int solves;
  final int tasksDone;
  final int points;
  final int rating;
  final bool isWorkDay;
  final bool froze;

  @override
  List<Object?> get props => [
    day,
    focusMinutes,
    solves,
    tasksDone,
    points,
    rating,
    isWorkDay,
    froze,
  ];
}

/// Aggregated progress summary derived purely from [DailyActivityInput] rows.
class ProgressSummary extends Equatable {
  const ProgressSummary({
    required this.days,
    required this.currentStreak,
    required this.totalPoints,
    required this.currentRating,
    required this.tierName,
  });

  final List<DailyStatsRecord> days;
  final int currentStreak;
  final int totalPoints;
  final int currentRating;
  final String tierName;

  @override
  List<Object?> get props => [
    days,
    currentStreak,
    totalPoints,
    currentRating,
    tierName,
  ];
}

/// Returns the Keystone tier title for [rating].
String tierForRating(int rating) {
  if (rating >= 1400) return 'Grandmaster';
  if (rating >= 1300) return 'Master';
  if (rating >= 1200) return 'Candidate Master';
  if (rating >= 1100) return 'Expert';
  if (rating >= 1000) return 'Specialist';
  if (rating >= 900) return 'Pupil';
  return 'Newbie';
}

/// Returns the points awarded for a single problem solve of [rating].
int pointsForSolve(int? rating) {
  if (rating == null || rating < 1000) return 1;
  if (rating < 1200) return 2;
  if (rating < 1400) return 3;
  return 4;
}

/// Pure deterministic engine implementing Keystone daily points, rating,
/// automatic weekly streak freezes, and current streak rules.
abstract final class ProgressRules {
  static const int startingRating = 800;
  static const int minRating = 100;
  static const int workDayMinFocusMinutes = 50;
  static const int marathonFocusMinutes = 300;
  static const int maxScoredTasksPerDay = 5;

  /// Computes full daily stats and summary purely from stored per-day inputs.
  static ProgressSummary compute({
    required String today,
    required List<DailyActivityInput> activities,
    int initialRating = startingRating,
    Set<String> preusedFreezeWeeks = const <String>{},
  }) {
    if (activities.isEmpty) {
      return ProgressSummary(
        days: const <DailyStatsRecord>[],
        currentStreak: 0,
        totalPoints: 0,
        currentRating: initialRating,
        tierName: tierForRating(initialRating),
      );
    }

    final byDay = <String, DailyActivityInput>{};
    for (final item in activities) {
      final existing = byDay[item.day];
      if (existing == null) {
        byDay[item.day] = item;
      } else {
        byDay[item.day] = DailyActivityInput(
          day: item.day,
          focusMinutes: existing.focusMinutes + item.focusMinutes,
          completedFocusBlocks:
              existing.completedFocusBlocks + item.completedFocusBlocks,
          completedContestBlocks:
              existing.completedContestBlocks + item.completedContestBlocks,
          solveRatings: <int?>[...existing.solveRatings, ...item.solveRatings],
          tasksDone: existing.tasksDone + item.tasksDone,
        );
      }
    }

    final sortedKeys = byDay.keys.toList()..sort();
    final earliestActivity = _parseDay(sortedKeys.first);
    final latestActivityDate = _parseDay(sortedKeys.last);
    final todayDate = _parseDay(today);
    // Keep the 365-day cap ONLY on materializing empty day rows in SQLite;
    // arithmetic (totalPoints + currentRating) covers ALL historical activity
    // with O(1) fast-forwarding across multi-year empty gaps.
    final materializationStart = todayDate.subtract(const Duration(days: 365));
    final startDate = earliestActivity.isBefore(materializationStart)
        ? materializationStart
        : earliestActivity;
    final endDate = latestActivityDate.isAfter(todayDate)
        ? latestActivityDate
        : todayDate;

    final usedFreezeWeeks = Set<String>.from(preusedFreezeWeeks);
    final computedDays = <DailyStatsRecord>[];
    var rating = initialRating;
    var totalPoints = 0;
    var uninterruptedDecay = 0;
    const maxUninterruptedDecay = 15;

    DailyStatsRecord processDay(DateTime cursor, DailyActivityInput input) {
      final dayKey = _formatDay(cursor);
      final solves = input.solveRatings.length;
      final isWorkDay =
          solves > 0 || input.focusMinutes >= workDayMinFocusMinutes;

      final taskPoints = input.tasksDone <= 0
          ? 0
          : (input.tasksDone > maxScoredTasksPerDay
                ? maxScoredTasksPerDay
                : input.tasksDone);
      final solvePoints = input.solveRatings.fold<int>(
        0,
        (sum, r) => sum + pointsForSolve(r),
      );
      final marathonBonus = input.focusMinutes >= marathonFocusMinutes ? 3 : 0;
      final points =
          taskPoints +
          solvePoints +
          input.completedFocusBlocks +
          input.completedContestBlocks +
          marathonBonus;

      final startOfDayRating = rating;
      final isPastDay = cursor.isBefore(todayDate);
      var froze = false;

      if (isWorkDay) {
        rating += 2;
        uninterruptedDecay = 0;
      } else if (isPastDay) {
        final weekKey = isoWeekKey(cursor);
        if (!usedFreezeWeeks.contains(weekKey)) {
          usedFreezeWeeks.add(weekKey);
          froze = true;
          // Item 27: a frozen day costs nothing and does not end the run.
        } else {
          // Item 27: cap uninterrupted missed-day decay at 15 points total.
          final remaining = maxUninterruptedDecay - uninterruptedDecay;
          final applied = remaining < 5 ? (remaining > 0 ? remaining : 0) : 5;
          rating -= applied;
          uninterruptedDecay += applied;
        }
      }

      final hasHardSolve = input.solveRatings.any(
        (r) => r != null && r >= startOfDayRating + 200,
      );
      if (hasHardSolve) {
        rating += 3;
      }

      if (rating < minRating) {
        rating = minRating;
      }

      totalPoints += points;
      return DailyStatsRecord(
        day: dayKey,
        focusMinutes: input.focusMinutes,
        solves: solves,
        tasksDone: input.tasksDone,
        points: points,
        rating: rating,
        isWorkDay: isWorkDay,
        froze: froze,
      );
    }

    // Fast-forward an empty past gap [gapStart .. gapEnd] in O(1) once decay
    // hits the cap (max 14 simulated days handles any ISO-week freezes).
    void advanceEmptyGap(DateTime gapStart, DateTime gapEnd) {
      if (gapStart.isAfter(gapEnd)) return;
      final totalGapDays = gapEnd.difference(gapStart).inDays + 1;
      if (totalGapDays <= 14) {
        for (
          var c = gapStart;
          !c.isAfter(gapEnd);
          c = c.add(const Duration(days: 1))
        ) {
          processDay(c, DailyActivityInput(day: _formatDay(c)));
        }
        return;
      }
      // Simulate the first 10 days (guaranteed to saturate decay=15 across
      // at most 2 ISO weeks), then jump straight to the end of the gap.
      final headEnd = gapStart.add(const Duration(days: 9));
      for (
        var c = gapStart;
        !c.isAfter(headEnd);
        c = c.add(const Duration(days: 1))
      ) {
        processDay(c, DailyActivityInput(day: _formatDay(c)));
      }
      if (uninterruptedDecay < maxUninterruptedDecay) {
        final remaining = maxUninterruptedDecay - uninterruptedDecay;
        rating -= remaining;
        if (rating < minRating) rating = minRating;
        uninterruptedDecay = maxUninterruptedDecay;
      }
      // The final week before resuming has at least one missed day, so mark
      // its ISO week as having consumed its freeze.
      usedFreezeWeeks.add(isoWeekKey(gapEnd));
    }

    // 1. Historical active days strictly before the 365-day materialization window.
    DateTime? prevHistorical;
    for (final key in sortedKeys) {
      final d = _parseDay(key);
      if (!d.isBefore(materializationStart)) break;
      if (prevHistorical != null) {
        advanceEmptyGap(
          prevHistorical.add(const Duration(days: 1)),
          d.subtract(const Duration(days: 1)),
        );
      }
      computedDays.add(processDay(d, byDay[key]!));
      prevHistorical = d;
    }
    if (prevHistorical != null) {
      advanceEmptyGap(
        prevHistorical.add(const Duration(days: 1)),
        materializationStart.subtract(const Duration(days: 1)),
      );
    }

    // 2. Materialized window (last 365 days through max(today, latest activity)).
    for (
      var cursor = startDate;
      !cursor.isAfter(endDate);
      cursor = cursor.add(const Duration(days: 1))
    ) {
      final dayKey = _formatDay(cursor);
      final input = byDay[dayKey] ?? DailyActivityInput(day: dayKey);
      computedDays.add(processDay(cursor, input));
    }

    final currentStreak = _computeCurrentStreak(computedDays, today);
    final currentRating = computedDays.last.rating;

    return ProgressSummary(
      days: List<DailyStatsRecord>.unmodifiable(computedDays),
      currentStreak: currentStreak,
      totalPoints: totalPoints,
      currentRating: currentRating,
      tierName: tierForRating(currentRating),
    );
  }

  /// Returns the ISO-8601 week key (`YYYY-Www`) for [date].
  static String isoWeekKey(DateTime date) {
    final utc = DateTime.utc(date.year, date.month, date.day);
    final thursday = utc.add(Duration(days: DateTime.thursday - utc.weekday));
    final firstJan = DateTime.utc(thursday.year, 1, 1);
    final weekNumber = (thursday.difference(firstJan).inDays ~/ 7) + 1;
    return '${thursday.year}-W${weekNumber.toString().padLeft(2, '0')}';
  }

  static int _computeCurrentStreak(List<DailyStatsRecord> days, String today) {
    var streak = 0;
    for (var i = days.length - 1; i >= 0; i--) {
      final record = days[i];
      if (record.day.compareTo(today) > 0) continue;

      if (record.day == today) {
        if (record.isWorkDay) {
          streak++;
        }
        // Today never breaks the streak before local midnight.
        continue;
      }

      if (record.isWorkDay) {
        streak++;
      } else if (record.froze) {
        // Frozen missed day preserves the streak without incrementing it.
        continue;
      } else {
        break;
      }
    }
    return streak;
  }

  static DateTime _parseDay(String day) {
    final parts = day.split('-');
    return DateTime.utc(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  static String _formatDay(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
