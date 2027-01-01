import 'dart:convert';

import '../../domain/entities/task_entity.dart';

/// Data-layer task model supporting SQLite map and REST JSON serialization.
class TaskModel extends TaskEntity {
  const TaskModel({
    required super.id,
    required super.title,
    super.description,
    super.priority = TaskPriority.medium,
    super.dueDate,
    super.isCompleted = false,
    super.isSynced = false,
    super.isDeleted = false,
    required super.updatedAt,
    super.category = TaskCategory.general,
    super.recurrence = TaskRecurrence.none,
    super.subtasks = const [],
    super.reminderMinutes,
    super.estimatedMinutes,
    super.completedAt,
  });

  factory TaskModel.fromEntity(TaskEntity entity) {
    return TaskModel(
      id: entity.id,
      title: entity.title,
      description: entity.description,
      priority: entity.priority,
      dueDate: entity.dueDate,
      isCompleted: entity.isCompleted,
      isSynced: entity.isSynced,
      isDeleted: entity.isDeleted,
      updatedAt: entity.updatedAt,
      category: entity.category,
      recurrence: entity.recurrence,
      subtasks: entity.subtasks,
      reminderMinutes: entity.reminderMinutes,
      estimatedMinutes: entity.estimatedMinutes,
      completedAt: entity.completedAt,
    );
  }

  factory TaskModel.fromMap(Map<String, dynamic> map) {
    return TaskModel(
      id: map['id'] as String,
      title: map['title'] as String,
      description: map['description'] as String?,
      priority: TaskPriority.fromInt(_parseInt(map['priority'], fallback: 1)),
      dueDate: _parseDate(map['due_date']),
      isCompleted: _parseBool(map['is_completed']),
      isSynced: _parseBool(map['is_synced']),
      isDeleted: _parseBool(map['is_deleted']),
      updatedAt: _parseDate(map['updated_at']) ?? DateTime.now().toUtc(),
      category: TaskCategory.fromString(map['category'] as String?),
      recurrence:
          TaskRecurrence.fromInt(_parseInt(map['recurrence'], fallback: 0)),
      subtasks: _parseSubtasks(map['subtasks_json'] ?? map['subtasks']),
      reminderMinutes: _parseNullableInt(map['reminder_minutes']),
      estimatedMinutes: _parseNullableInt(map['estimated_minutes']),
      completedAt: _parseDate(map['completed_at']),
    );
  }

  factory TaskModel.fromJson(Map<String, dynamic> json) {
    return TaskModel(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      description: json['description'] as String?,
      priority: TaskPriority.fromInt(_parseInt(json['priority'], fallback: 0)),
      dueDate: _parseDate(json['due_date'] ?? json['dueDate']),
      isCompleted: _parseBool(json['is_completed'] ?? json['isCompleted']),
      isSynced: true,
      isDeleted: _parseBool(json['is_deleted'] ?? json['isDeleted']),
      updatedAt: _parseDate(json['updated_at'] ?? json['updatedAt']) ??
          DateTime.now().toUtc(),
      category: TaskCategory.fromString(json['category'] as String?),
      recurrence:
          TaskRecurrence.fromInt(_parseInt(json['recurrence'], fallback: 0)),
      subtasks: _parseSubtasks(json['subtasks'] ?? json['subtasks_json']),
      reminderMinutes:
          _parseNullableInt(json['reminder_minutes'] ?? json['reminderMinutes']),
      estimatedMinutes:
          _parseNullableInt(json['estimated_minutes'] ?? json['estimatedMinutes']),
      completedAt: _parseDate(json['completed_at'] ?? json['completedAt']),
    );
  }

  TaskEntity toEntity() {
    return TaskEntity(
      id: id,
      title: title,
      description: description,
      priority: priority,
      dueDate: dueDate,
      isCompleted: isCompleted,
      isSynced: isSynced,
      isDeleted: isDeleted,
      updatedAt: updatedAt,
      category: category,
      recurrence: recurrence,
      subtasks: subtasks,
      reminderMinutes: reminderMinutes,
      estimatedMinutes: estimatedMinutes,
      completedAt: completedAt,
    );
  }

  static String normalizeUtcIso(DateTime value) {
    final utc = value.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    String six(int n) => n.toString().padLeft(6, '0');
    final micros = utc.microsecond + utc.millisecond * 1000;
    return '${utc.year.toString().padLeft(4, '0')}-${two(utc.month)}-${two(utc.day)}'
        'T${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)}'
        '.${six(micros)}Z';
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'priority': priority.value,
      'due_date': dueDate == null ? null : normalizeUtcIso(dueDate!),
      'is_completed': isCompleted ? 1 : 0,
      'is_synced': isSynced ? 1 : 0,
      'is_deleted': isDeleted ? 1 : 0,
      'updated_at': normalizeUtcIso(updatedAt),
      'category': category.value,
      'recurrence': recurrence.value,
      'subtasks_json': jsonEncode(subtasks.map((s) => s.toJson()).toList()),
      'reminder_minutes': reminderMinutes,
      'estimated_minutes': estimatedMinutes,
      'completed_at': completedAt == null ? null : normalizeUtcIso(completedAt!),
    };
  }

  Map<String, dynamic> toJson({String? userId}) {
    final map = <String, dynamic>{
      'id': id,
      'title': title,
      'description': description,
      'priority': priority.value,
      'due_date': dueDate == null ? null : normalizeUtcIso(dueDate!),
      'is_completed': isCompleted,
      'is_deleted': isDeleted,
      'updated_at': normalizeUtcIso(updatedAt),
      'category': category.value,
      'recurrence': recurrence.value,
      'subtasks': subtasks.map((s) => s.toJson()).toList(),
      'reminder_minutes': reminderMinutes,
      'estimated_minutes': estimatedMinutes,
      'completed_at': completedAt == null ? null : normalizeUtcIso(completedAt!),
    };
    if (userId != null && userId.isNotEmpty) {
      map['user_id'] = userId;
    }
    return map;
  }

  @override
  TaskModel copyWith({
    String? id,
    String? title,
    String? description,
    bool clearDescription = false,
    TaskPriority? priority,
    DateTime? dueDate,
    bool clearDueDate = false,
    bool? isCompleted,
    bool? isSynced,
    bool? isDeleted,
    DateTime? updatedAt,
    TaskCategory? category,
    TaskRecurrence? recurrence,
    List<SubTask>? subtasks,
    int? reminderMinutes,
    bool clearReminderMinutes = false,
    int? estimatedMinutes,
    bool clearEstimatedMinutes = false,
    DateTime? completedAt,
    bool clearCompletedAt = false,
  }) {
    return TaskModel(
      id: id ?? this.id,
      title: title ?? this.title,
      description:
          clearDescription ? null : (description ?? this.description),
      priority: priority ?? this.priority,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      isCompleted: isCompleted ?? this.isCompleted,
      isSynced: isSynced ?? this.isSynced,
      isDeleted: isDeleted ?? this.isDeleted,
      updatedAt: updatedAt ?? this.updatedAt,
      category: category ?? this.category,
      recurrence: recurrence ?? this.recurrence,
      subtasks: subtasks ?? this.subtasks,
      reminderMinutes: clearReminderMinutes
          ? null
          : (reminderMinutes ?? this.reminderMinutes),
      estimatedMinutes: clearEstimatedMinutes
          ? null
          : (estimatedMinutes ?? this.estimatedMinutes),
      completedAt:
          clearCompletedAt ? null : (completedAt ?? this.completedAt),
    );
  }

  static bool _parseBool(dynamic raw) {
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    if (raw is String) return raw.toLowerCase() == 'true' || raw == '1';
    return false;
  }

  static int _parseInt(dynamic raw, {required int fallback}) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw) ?? fallback;
    return fallback;
  }

  static int? _parseNullableInt(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw);
    return null;
  }

  static DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw.toUtc();
    if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw)?.toUtc();
    return null;
  }

  static List<SubTask> _parseSubtasks(dynamic raw) {
    if (raw == null) return const [];
    try {
      final dynamic decoded =
          raw is String ? (raw.isEmpty ? const <dynamic>[] : jsonDecode(raw)) : raw;
      if (decoded is List) {
        return decoded
            .whereType<Map<dynamic, dynamic>>()
            .map((e) => SubTask.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {
      return const [];
    }
    return const [];
  }
}
