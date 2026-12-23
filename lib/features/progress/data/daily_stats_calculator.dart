import '../../../core/database/local_database.dart';
import '../../../core/time/clock.dart';
import '../domain/progress_rules.dart';

/// Computes and idempotently persists the `daily_stats` projection table.
///
/// This class is the sole writer of `daily_stats`.
class DailyStatsCalculator {
  DailyStatsCalculator({
    required LocalDatabase database,
    required Clock clock,
  }) : _database = database,
       _clock = clock;

  final LocalDatabase _database;
  final Clock _clock;

  /// Reads all non-deleted source records (`tasks`, `focus_sessions`,
  /// `proof_events`, and `streak_freezes`), groups them by local `YYYY-MM-DD`
  /// day, runs [ProgressRules.compute], and atomically replaces `daily_stats`.
  Future<ProgressSummary> rebuildAll() async {
    final db = await _database.database;
    final now = _clock.now();
    final todayKey = _formatLocalDay(now);
    final computedAt = now.toUtc().toIso8601String();

    final buckets = <String, _MutableDayBucket>{};

    _MutableDayBucket bucketFor(String day) =>
        buckets.putIfAbsent(day, _MutableDayBucket.new);

    // 1. Completed, non-deleted tasks.
    final taskRows = await db.query(
      LocalDatabase.tasksTable,
      columns: const ['completed_at', 'updated_at'],
      where: 'is_deleted = 0 AND is_completed = 1',
    );
    for (final row in taskRows) {
      final rawTimestamp =
          (row['completed_at'] as String?) ?? (row['updated_at'] as String?);
      if (rawTimestamp == null || rawTimestamp.isEmpty) continue;
      final parsed = DateTime.tryParse(rawTimestamp);
      if (parsed == null) continue;
      bucketFor(_formatLocalDay(parsed)).tasksDone++;
    }

    // 2. Non-deleted focus sessions.
    final sessionRows = await db.query(
      LocalDatabase.focusSessionsTable,
      columns: const ['started_at', 'actual_minutes', 'status', 'kind'],
      where: 'is_deleted = 0',
    );
    for (final row in sessionRows) {
      final rawStartedAt = row['started_at'] as String?;
      if (rawStartedAt == null || rawStartedAt.isEmpty) continue;
      final parsed = DateTime.tryParse(rawStartedAt);
      if (parsed == null) continue;

      final bucket = bucketFor(_formatLocalDay(parsed));
      final actualMinutes = (row['actual_minutes'] as int?) ?? 0;
      if (actualMinutes > 0) {
        bucket.focusMinutes += actualMinutes;
      }

      final status = row['status'] as String?;
      final kind = row['kind'] as String?;
      if (status == 'completed') {
        if (kind == 'contest') {
          bucket.completedContestBlocks++;
        } else {
          bucket.completedFocusBlocks++;
        }
      }
    }

    // 3. Non-deleted proof events (solves).
    final proofRows = await db.query(
      LocalDatabase.proofEventsTable,
      columns: const ['kind', 'rating', 'occurred_at'],
      where: 'is_deleted = 0',
    );
    for (final row in proofRows) {
      final kind = row['kind'] as String?;
      if (kind != 'solve') continue;

      final rawOccurredAt = row['occurred_at'] as String?;
      if (rawOccurredAt == null || rawOccurredAt.isEmpty) continue;
      final parsed = DateTime.tryParse(rawOccurredAt);
      if (parsed == null) continue;

      final rating = row['rating'] as int?;
      bucketFor(_formatLocalDay(parsed)).solveRatings.add(rating);
    }

    // 4. Pre-used streak freeze weeks.
    final freezeRows = await db.query(
      LocalDatabase.streakFreezesTable,
      columns: const ['week_key'],
    );
    final preusedFreezeWeeks = <String>{
      for (final row in freezeRows)
        if (row['week_key'] is String &&
            (row['week_key'] as String).isNotEmpty)
          row['week_key'] as String,
    };

    final activities = buckets.entries
        .map(
          (entry) => DailyActivityInput(
            day: entry.key,
            focusMinutes: entry.value.focusMinutes,
            completedFocusBlocks: entry.value.completedFocusBlocks,
            completedContestBlocks: entry.value.completedContestBlocks,
            solveRatings: entry.value.solveRatings,
            tasksDone: entry.value.tasksDone,
          ),
        )
        .toList(growable: false);

    final summary = ProgressRules.compute(
      today: todayKey,
      activities: activities,
      preusedFreezeWeeks: preusedFreezeWeeks,
    );

    await db.transaction((txn) async {
      await txn.delete(LocalDatabase.dailyStatsTable);
      for (final record in summary.days) {
        await txn.insert(LocalDatabase.dailyStatsTable, {
          'day': record.day,
          'focus_minutes': record.focusMinutes,
          'solves': record.solves,
          'tasks_done': record.tasksDone,
          'points': record.points,
          'rating': record.rating,
          'is_work_day': record.isWorkDay ? 1 : 0,
          'froze': record.froze ? 1 : 0,
          'computed_at': computedAt,
        });
      }
    });

    return summary;
  }

  static String _formatLocalDay(DateTime dateTime) {
    final local = dateTime.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}

class _MutableDayBucket {
  int focusMinutes = 0;
  int completedFocusBlocks = 0;
  int completedContestBlocks = 0;
  final List<int?> solveRatings = <int?>[];
  int tasksDone = 0;
}
