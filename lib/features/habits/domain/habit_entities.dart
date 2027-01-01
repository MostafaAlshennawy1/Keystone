import 'package:equatable/equatable.dart';

/// A recurring daily/weekly habit kept strictly separate from Keystone tasks,
/// points, rating, and `daily_stats`.
class HabitEntity extends Equatable {
  const HabitEntity({
    required this.id,
    required this.title,
    this.targetDaysMask = 127, // All 7 days (Mon=bit0 .. Sun=bit6)
    this.sortOrder = 0,
    this.archived = false,
    this.isSynced = false,
    this.isDeleted = false,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final int targetDaysMask;
  final int sortOrder;
  final bool archived;
  final bool isSynced;
  final bool isDeleted;
  final DateTime updatedAt;

  /// Returns true when this habit is scheduled for [localDate]'s weekday.
  bool isScheduledFor(DateTime localDate) {
    final bit = 1 << (localDate.weekday - 1);
    return !archived && !isDeleted && (targetDaysMask & bit) != 0;
  }

  Map<String, Object?> toRow() => {
    'id': id,
    'title': title,
    'target_days_mask': targetDaysMask,
    'sort_order': sortOrder,
    'archived': archived ? 1 : 0,
    'is_synced': isSynced ? 1 : 0,
    'is_deleted': isDeleted ? 1 : 0,
    'updated_at': _utcMicros(updatedAt),
  };

  factory HabitEntity.fromRow(Map<String, Object?> row) => HabitEntity(
    id: row['id'] as String,
    title: row['title'] as String,
    targetDaysMask: (row['target_days_mask'] as int?) ?? 127,
    sortOrder: (row['sort_order'] as int?) ?? 0,
    archived: ((row['archived'] as int?) ?? 0) == 1,
    isSynced: ((row['is_synced'] as int?) ?? 0) == 1,
    isDeleted: ((row['is_deleted'] as int?) ?? 0) == 1,
    updatedAt: DateTime.parse(row['updated_at'] as String).toUtc(),
  );

  @override
  List<Object?> get props => [
    id,
    title,
    targetDaysMask,
    sortOrder,
    archived,
    isSynced,
    isDeleted,
    updatedAt,
  ];
}

/// Deterministic completion record for a single habit on a local `YYYY-MM-DD`.
class HabitLog extends Equatable {
  const HabitLog({
    required this.id,
    required this.habitId,
    required this.day,
    this.completed = true,
    this.isSynced = false,
    this.isDeleted = false,
    required this.updatedAt,
  });

  static String deterministicId(String habitId, String day) => '$habitId:$day';

  final String id;
  final String habitId;
  final String day;
  final bool completed;
  final bool isSynced;
  final bool isDeleted;
  final DateTime updatedAt;

  Map<String, Object?> toRow() => {
    'id': id,
    'habit_id': habitId,
    'day': day,
    'completed': completed ? 1 : 0,
    'is_synced': isSynced ? 1 : 0,
    'is_deleted': isDeleted ? 1 : 0,
    'updated_at': _utcMicros(updatedAt),
  };

  factory HabitLog.fromRow(Map<String, Object?> row) => HabitLog(
    id: row['id'] as String,
    habitId: row['habit_id'] as String,
    day: row['day'] as String,
    completed: ((row['completed'] as int?) ?? 0) == 1,
    isSynced: ((row['is_synced'] as int?) ?? 0) == 1,
    isDeleted: ((row['is_deleted'] as int?) ?? 0) == 1,
    updatedAt: DateTime.parse(row['updated_at'] as String).toUtc(),
  );

  @override
  List<Object?> get props => [
    id,
    habitId,
    day,
    completed,
    isSynced,
    isDeleted,
    updatedAt,
  ];
}

String _utcMicros(DateTime dt) {
  final u = dt.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  String six(int n) => n.toString().padLeft(6, '0');
  final micros = u.microsecond + u.millisecond * 1000;
  return '${u.year.toString().padLeft(4, '0')}-${two(u.month)}-${two(u.day)}'
      'T${two(u.hour)}:${two(u.minute)}:${two(u.second)}.${six(micros)}Z';
}
