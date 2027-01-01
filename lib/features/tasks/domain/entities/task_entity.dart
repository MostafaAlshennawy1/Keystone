import 'package:equatable/equatable.dart';

/// Priority levels for a task, persisted as integers in SQLite and JSON.
enum TaskPriority {
  low(0, 'Low'),
  medium(1, 'Medium'),
  high(2, 'High');

  const TaskPriority(this.value, this.label);

  final int value;
  final String label;

  static TaskPriority fromInt(int val) {
    return TaskPriority.values.firstWhere(
      (priority) => priority.value == val,
      orElse: () => TaskPriority.low,
    );
  }
}

/// Categories for organizing tasks, persisted as strings in SQLite and JSON.
enum TaskCategory {
  general('general', 'General'),
  work('work', 'Work'),
  study('study', 'Study'),
  personal('personal', 'Personal'),
  urgent('urgent', 'Urgent');

  const TaskCategory(this.value, this.label);

  final String value;
  final String label;

  static TaskCategory fromString(String? val) {
    if (val == null || val.isEmpty) return TaskCategory.general;
    final normalized = val.trim().toLowerCase();
    return TaskCategory.values.firstWhere(
      (category) => category.value == normalized,
      orElse: () => TaskCategory.general,
    );
  }
}

/// Recurrence intervals for repeating tasks, persisted as integers.
enum TaskRecurrence {
  none(0, 'None'),
  daily(1, 'Daily'),
  weekly(2, 'Weekly'),
  monthly(3, 'Monthly');

  const TaskRecurrence(this.value, this.label);

  final int value;
  final String label;

  static TaskRecurrence fromInt(int val) {
    return TaskRecurrence.values.firstWhere(
      (recurrence) => recurrence.value == val,
      orElse: () => TaskRecurrence.none,
    );
  }
}

/// Checklist item nested within a [TaskEntity].
class SubTask extends Equatable {
  const SubTask({
    required this.id,
    required this.title,
    this.isCompleted = false,
    this.note,
  });

  final String id;
  final String title;
  final bool isCompleted;
  final String? note;

  bool get hasNote => note != null && note!.trim().isNotEmpty;

  SubTask copyWith({
    String? id,
    String? title,
    bool? isCompleted,
    String? note,
    bool clearNote = false,
  }) {
    return SubTask(
      id: id ?? this.id,
      title: title ?? this.title,
      isCompleted: isCompleted ?? this.isCompleted,
      note: clearNote ? null : (note ?? this.note),
    );
  }

  factory SubTask.fromJson(Map<String, dynamic> json) {
    final rawCompleted = json['isCompleted'] ?? json['is_completed'];
    final completed = rawCompleted is bool
        ? rawCompleted
        : (rawCompleted == 1 || rawCompleted == '1');
    final rawNote = json['note']?.toString().trim();
    return SubTask(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      isCompleted: completed,
      note: (rawNote == null || rawNote.isEmpty) ? null : rawNote,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'id': id,
      'title': title,
      'isCompleted': isCompleted,
    };
    final trimmed = note?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      map['note'] = trimmed;
    }
    return map;
  }

  @override
  List<Object?> get props => [id, title, isCompleted, note];
}

/// Pure domain representation of a user task.
class TaskEntity extends Equatable {
  const TaskEntity({
    required this.id,
    required this.title,
    this.description,
    this.priority = TaskPriority.medium,
    this.dueDate,
    this.isCompleted = false,
    this.isSynced = false,
    this.isDeleted = false,
    required this.updatedAt,
    this.category = TaskCategory.general,
    this.recurrence = TaskRecurrence.none,
    this.subtasks = const [],
    this.reminderMinutes,
    this.estimatedMinutes,
    this.completedAt,
  });

  final String id;
  final String title;
  final String? description;
  final TaskPriority priority;
  final DateTime? dueDate;
  final bool isCompleted;
  final bool isSynced;
  final bool isDeleted;
  final DateTime updatedAt;
  final TaskCategory category;
  final TaskRecurrence recurrence;
  final List<SubTask> subtasks;
  final int? reminderMinutes;
  final int? estimatedMinutes;
  final DateTime? completedAt;

  bool get isOverdue =>
      !isCompleted && dueDate != null && dueDate!.isBefore(DateTime.now());

  double get subtaskProgress {
    if (subtasks.isEmpty) return 0;
    return completedSubtaskCount / subtasks.length;
  }

  int get completedSubtaskCount =>
      subtasks.where((s) => s.isCompleted).length;

  TaskEntity copyWith({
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
    return TaskEntity(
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

  @override
  List<Object?> get props => [
        id,
        title,
        description,
        priority,
        dueDate,
        isCompleted,
        isSynced,
        isDeleted,
        updatedAt,
        category,
        recurrence,
        subtasks,
        reminderMinutes,
        estimatedMinutes,
        completedAt,
      ];
}
