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
    this.pausedAt,
    this.pausedSeconds = 0,
    this.reflectionNote,
    this.focusQuality,
    required this.updatedAt,
    this.isSynced = false,
    this.isDeleted = false,
  });

  static const String statusRunning = 'running';
  static const String statusCompleted = 'completed';
  static const String statusAbandoned = 'abandoned';

  static const String kindFocus = 'focus';
  static const String kindContest = 'contest';

  static const String qualityDeep = 'deep';
  static const String qualitySteady = 'steady';
  static const String qualityDistracted = 'distracted';

  final String id;
  final String? taskId;
  final DateTime startedAt;
  final DateTime? endedAt;
  final int plannedMinutes;
  final int actualMinutes;
  final String status;
  final String kind;
  final DateTime? pausedAt;
  final int pausedSeconds;
  final String? reflectionNote;
  final String? focusQuality;
  final DateTime updatedAt;
  final bool isSynced;
  final bool isDeleted;

  bool get isRunning => status == statusRunning;
  bool get isPaused => pausedAt != null;

  /// Planned end adjusted by accumulated pause seconds.
  DateTime get plannedEndAt => startedAt
      .toUtc()
      .add(Duration(minutes: plannedMinutes, seconds: pausedSeconds));

  /// Actual focused duration up to [nowUtc] (frozen at [pausedAt] when paused).
  Duration elapsedFocused(DateTime nowUtc) {
    final reference = (pausedAt ?? nowUtc).toUtc();
    final elapsed =
        reference.difference(startedAt.toUtc()) -
        Duration(seconds: pausedSeconds);
    return elapsed.isNegative ? Duration.zero : elapsed;
  }

  Duration remainingFocused(DateTime nowUtc) {
    final remaining =
        Duration(minutes: plannedMinutes) - elapsedFocused(nowUtc);
    return remaining.isNegative ? Duration.zero : remaining;
  }

  /// Exact integer check for `minutes >= 80%` of [plannedMinutes].
  bool meetsCompletionThreshold(int minutes) =>
      minutes * 5 >= plannedMinutes * 4;

  FocusSession copyWith({
    String? id,
    Object? taskId = _unset,
    DateTime? startedAt,
    Object? endedAt = _unset,
    int? plannedMinutes,
    int? actualMinutes,
    String? status,
    String? kind,
    Object? pausedAt = _unset,
    int? pausedSeconds,
    Object? reflectionNote = _unset,
    Object? focusQuality = _unset,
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
      pausedAt: identical(pausedAt, _unset)
          ? this.pausedAt
          : pausedAt as DateTime?,
      pausedSeconds: pausedSeconds ?? this.pausedSeconds,
      reflectionNote: identical(reflectionNote, _unset)
          ? this.reflectionNote
          : reflectionNote as String?,
      focusQuality: identical(focusQuality, _unset)
          ? this.focusQuality
          : focusQuality as String?,
      updatedAt: updatedAt ?? this.updatedAt,
      isSynced: isSynced ?? this.isSynced,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  static String _utcMicros(DateTime dt) {
    final u = dt.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    String six(int n) => n.toString().padLeft(6, '0');
    final micros = u.microsecond + u.millisecond * 1000;
    return '${u.year.toString().padLeft(4, '0')}-${two(u.month)}-${two(u.day)}'
        'T${two(u.hour)}:${two(u.minute)}:${two(u.second)}.${six(micros)}Z';
  }

  Map<String, Object?> toRow() {
    return <String, Object?>{
      'id': id,
      'task_id': taskId,
      'started_at': _utcMicros(startedAt),
      'ended_at': endedAt == null ? null : _utcMicros(endedAt!),
      'planned_minutes': plannedMinutes,
      'actual_minutes': actualMinutes,
      'status': status,
      'kind': kind,
      'paused_at': pausedAt == null ? null : _utcMicros(pausedAt!),
      'paused_seconds': pausedSeconds,
      'reflection_note': reflectionNote,
      'focus_quality': focusQuality,
      'is_synced': isSynced ? 1 : 0,
      'is_deleted': isDeleted ? 1 : 0,
      'updated_at': _utcMicros(updatedAt),
    };
  }

  factory FocusSession.fromRow(Map<String, Object?> row) {
    final endedAtRaw = row['ended_at'] as String?;
    final pausedAtRaw = row['paused_at'] as String?;
    return FocusSession(
      id: row['id'] as String,
      taskId: row['task_id'] as String?,
      startedAt: DateTime.parse(row['started_at'] as String).toUtc(),
      endedAt: endedAtRaw != null ? DateTime.parse(endedAtRaw).toUtc() : null,
      plannedMinutes: row['planned_minutes'] as int? ?? 50,
      actualMinutes: row['actual_minutes'] as int? ?? 0,
      status: row['status'] as String? ?? statusRunning,
      kind: row['kind'] as String? ?? kindFocus,
      pausedAt: pausedAtRaw != null
          ? DateTime.parse(pausedAtRaw).toUtc()
          : null,
      pausedSeconds: row['paused_seconds'] as int? ?? 0,
      reflectionNote: row['reflection_note'] as String?,
      focusQuality: row['focus_quality'] as String?,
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
    pausedAt,
    pausedSeconds,
    reflectionNote,
    focusQuality,
    updatedAt,
    isSynced,
    isDeleted,
  ];
}
