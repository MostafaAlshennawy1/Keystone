import 'package:equatable/equatable.dart';

const Object _unset = Object();

/// Represents a single focused work or contest session persisted in SQLite.
class FocusSession extends Equatable {
  const FocusSession({
    required this.id,
    this.taskId,
    required this.startedAt,
    this.endedAt,
    this.plannedMinutes = 50,
    this.actualMinutes = 0,
    this.status = statusRunning,
    this.kind = kindFocus,
    required this.updatedAt,
    this.isSynced = false,
    this.isDeleted = false,
  });

  static const String statusRunning = 'running';
  static const String statusCompleted = 'completed';
  static const String statusAbandoned = 'abandoned';

  static const String kindFocus = 'focus';
  static const String kindContest = 'contest';

  final String id;
  final String? taskId;
  final DateTime startedAt;
  final DateTime? endedAt;
  final int plannedMinutes;
  final int actualMinutes;
  final String status;
  final String kind;
  final DateTime updatedAt;
  final bool isSynced;
  final bool isDeleted;

  bool get isRunning => status == statusRunning;

  DateTime get plannedEndAt =>
      startedAt.toUtc().add(Duration(minutes: plannedMinutes));

  FocusSession copyWith({
    String? id,
    Object? taskId = _unset,
    DateTime? startedAt,
    Object? endedAt = _unset,
    int? plannedMinutes,
    int? actualMinutes,
    String? status,
    String? kind,
    DateTime? updatedAt,
    bool? isSynced,
    bool? isDeleted,
  }) {
    return FocusSession(
      id: id ?? this.id,
      taskId: identical(taskId, _unset) ? this.taskId : taskId as String?,
      startedAt: startedAt ?? this.startedAt,
      endedAt: identical(endedAt, _unset) ? this.endedAt : endedAt as DateTime?,
      plannedMinutes: plannedMinutes ?? this.plannedMinutes,
      actualMinutes: actualMinutes ?? this.actualMinutes,
      status: status ?? this.status,
      kind: kind ?? this.kind,
      updatedAt: updatedAt ?? this.updatedAt,
      isSynced: isSynced ?? this.isSynced,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, Object?> toRow() {
    return <String, Object?>{
      'id': id,
      'task_id': taskId,
      'started_at': startedAt.toUtc().toIso8601String(),
      'ended_at': endedAt?.toUtc().toIso8601String(),
      'planned_minutes': plannedMinutes,
      'actual_minutes': actualMinutes,
      'status': status,
      'kind': kind,
      'is_synced': isSynced ? 1 : 0,
      'is_deleted': isDeleted ? 1 : 0,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory FocusSession.fromRow(Map<String, Object?> row) {
    final endedAtRaw = row['ended_at'] as String?;
    return FocusSession(
      id: row['id'] as String,
      taskId: row['task_id'] as String?,
      startedAt: DateTime.parse(row['started_at'] as String).toUtc(),
      endedAt: endedAtRaw != null ? DateTime.parse(endedAtRaw).toUtc() : null,
      plannedMinutes: row['planned_minutes'] as int? ?? 50,
      actualMinutes: row['actual_minutes'] as int? ?? 0,
      status: row['status'] as String? ?? statusRunning,
      kind: row['kind'] as String? ?? kindFocus,
      updatedAt: DateTime.parse(row['updated_at'] as String).toUtc(),
      isSynced: (row['is_synced'] as int? ?? 0) == 1,
      isDeleted: (row['is_deleted'] as int? ?? 0) == 1,
    );
  }

  @override
  List<Object?> get props => [
    id,
    taskId,
    startedAt,
    endedAt,
    plannedMinutes,
    actualMinutes,
    status,
    kind,
    updatedAt,
    isSynced,
    isDeleted,
  ];
}
