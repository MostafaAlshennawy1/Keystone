import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;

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
    bool Function()? isPullIncomplete,
  }) : _database = database,
       _clock = clock,
       _isPullIncomplete = isPullIncomplete;

  final LocalDatabase _database;
  final Clock _clock;
  bool Function()? _isPullIncomplete;

  /// Attaches a dynamic guard returning `true` when the latest sync pull
  /// failed or aborted early (prevents writing lowered scores from half data).
  void setPullIncompleteGuard(bool Function()? guard) {
    _isPullIncomplete = guard;
  }

  /// Whether the most recent call to [rebuildAll] was skipped due to an
  /// incomplete pull.
  bool get isWaitingForFullSync => _isPullIncomplete?.call() ?? false;

  /// Reads all non-deleted source records (`tasks`, `focus_sessions`,
  /// `proof_events`, and `streak_freezes`), groups them by local `YYYY-MM-DD`
  /// day, runs [ProgressRules.compute], and atomically replaces `daily_stats`.
  ///
  /// When an incomplete sync pull is active, skips all writes and returns the
  /// last persisted snapshot from `daily_stats`.
  Future<ProgressSummary> rebuildAll() async {
    final db = await _database.database;
    final now = _clock.now();
    final todayKey = _formatLocalDay(now);
    final computedAt = now.toUtc().toIso8601String();

    if (_isPullIncomplete?.call() ?? false) {
      return _readStoredSummary(db, todayKey);
    }

    final buckets = <String, _MutableDayBucket>{};

    _MutableDayBucket bucketFor(String day) =>
        buckets.putIfAbsent(day, _MutableDayBucket.new);

    // 1. Completed, non-deleted tasks.
    // Item 18: credit completion strictly from completed_at; never fall back
    // to updated_at (editing an old completed task must not move its day).
    final taskRows = await db.query(
      LocalDatabase.tasksTable,
      columns: const ['completed_at'],
      where: 'is_deleted = 0 AND is_completed = 1 AND completed_at IS NOT NULL',
    );
    for (final row in taskRows) {
      final rawTimestamp = row['completed_at'] as String?;
      if (rawTimestamp == null || rawTimestamp.isEmpty) continue;
      final parsed = DateTime.tryParse(rawTimestamp);
      if (parsed == null) continue;
      bucketFor(_formatLocalDay(parsed)).tasksDone++;
    }

    // 2. Non-deleted focus sessions (credited to ended_at day, falling back
    // to started_at only while still running — Item 29).
    final sessionRows = await db.query(
      LocalDatabase.focusSessionsTable,
      columns: const ['started_at', 'ended_at', 'actual_minutes', 'status', 'kind'],
      where: 'is_deleted = 0',
    );
    for (final row in sessionRows) {
      final rawTimestamp =
          (row['ended_at'] as String?) ?? (row['started_at'] as String?);
      if (rawTimestamp == null || rawTimestamp.isEmpty) continue;
      final parsed = DateTime.tryParse(rawTimestamp);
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

    // Diff-only persistence (Items 12 & 51): never wipe daily_stats or bump
    // computed_at on unchanged days so no unnecessary uploads happen.
    final computedDays = <String>{};
    await db.transaction((txn) async {
      final existingRows = await txn.query(LocalDatabase.dailyStatsTable);
      final existingByDay = {
        for (final row in existingRows)
          if (row['day'] is String) row['day'] as String: row,
      };

      // Item 56: batch all changed inserts into one commit to minimize web
      // service-worker/IndexedDB crossings.
      final batch = txn.batch();
      var hasWrites = false;

      for (final record in summary.days) {
        computedDays.add(record.day);
        final isWorkDay = record.isWorkDay ? 1 : 0;
        final froze = record.froze ? 1 : 0;
        final existing = existingByDay[record.day];
        if (existing != null &&
            existing['focus_minutes'] == record.focusMinutes &&
            existing['solves'] == record.solves &&
            existing['tasks_done'] == record.tasksDone &&
            existing['points'] == record.points &&
            existing['rating'] == record.rating &&
            existing['is_work_day'] == isWorkDay &&
            existing['froze'] == froze) {
          continue;
        }

        hasWrites = true;
        batch.insert(
          LocalDatabase.dailyStatsTable,
          {
            'day': record.day,
            'focus_minutes': record.focusMinutes,
            'solves': record.solves,
            'tasks_done': record.tasksDone,
            'points': record.points,
            'rating': record.rating,
            'is_work_day': isWorkDay,
            'froze': froze,
            'computed_at': computedAt,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      // Zero out dropped days (instead of deleting) so LWW propagates the
      // change and another device's stale row cannot resurrect it.
      for (final entry in existingByDay.entries) {
        if (computedDays.contains(entry.key)) continue;
        final prev = entry.value;
        final alreadyZero =
            (prev['focus_minutes'] ?? 0) == 0 &&
            (prev['solves'] ?? 0) == 0 &&
            (prev['tasks_done'] ?? 0) == 0 &&
            (prev['points'] ?? 0) == 0 &&
            (prev['rating'] ?? 0) == 0 &&
            (prev['is_work_day'] ?? 0) == 0 &&
            (prev['froze'] ?? 0) == 0;
        if (alreadyZero) continue;

        hasWrites = true;
        batch.insert(
          LocalDatabase.dailyStatsTable,
          {
            'day': entry.key,
            'focus_minutes': 0,
            'solves': 0,
            'tasks_done': 0,
            'points': 0,
            'rating': 0,
            'is_work_day': 0,
            'froze': 0,
            'computed_at': computedAt,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (hasWrites) {
        await batch.commit(noResult: true);
      }
    });

    return summary;
  }

  Future<ProgressSummary> _readStoredSummary(
    dynamic db,
    String todayKey,
  ) async {
    final rows = await db.query(
      LocalDatabase.dailyStatsTable,
      orderBy: 'day ASC',
    );
    final records = <DailyStatsRecord>[
      for (final row in rows)
        if (row['day'] is String)
          DailyStatsRecord(
            day: row['day'] as String,
            focusMinutes: (row['focus_minutes'] as int?) ?? 0,
            solves: (row['solves'] as int?) ?? 0,
            tasksDone: (row['tasks_done'] as int?) ?? 0,
            points: (row['points'] as int?) ?? 0,
            rating: (row['rating'] as int?) ?? 0,
            isWorkDay: ((row['is_work_day'] as int?) ?? 0) == 1,
            froze: ((row['froze'] as int?) ?? 0) == 1,
          ),
    ];
    final totalPoints = records.fold<int>(0, (sum, r) => sum + r.points);
    // Skip zeroed days (rating == 0) when picking the last real rating.
    var currentRating = ProgressRules.startingRating;
    for (var i = records.length - 1; i >= 0; i--) {
      if (records[i].rating > 0) {
        currentRating = records[i].rating;
        break;
      }
    }
    var streak = 0;
    for (var i = records.length - 1; i >= 0; i--) {
      final r = records[i];
      if (r.day.compareTo(todayKey) > 0) continue;
      if (r.day == todayKey) {
        if (r.isWorkDay) streak++;
        continue;
      }
      if (r.isWorkDay) {
        streak++;
      } else if (r.froze) {
        continue;
      } else {
        break;
      }
    }
    return ProgressSummary(
      days: List<DailyStatsRecord>.unmodifiable(records),
      currentStreak: streak,
      totalPoints: totalPoints,
      currentRating: currentRating,
      tierName: tierForRating(currentRating),
    );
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
