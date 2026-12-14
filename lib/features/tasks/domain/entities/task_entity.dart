import 'package:equatable/equatable.dart';

/// Priority levels for a task, persisted as integers in SQLite and JSON.
enum TaskPriority {
  low(0),
  medium(1),
  high(2);

  const TaskPriority(this.value);

  final int value;

  static TaskPriority fromInt(int val) {
    return TaskPriority.values.firstWhere(
      (priority) => priority.value == val,
      orElse: () => TaskPriority.low,
    );
  }
}

/// Pure domain representation of a user task.
class TaskEntity extends Equatable {
  const TaskEntity({
    required this.id,
    required this.title,
    this.description,
    required this.priority,
    this.dueDate,
    required this.isCompleted,
    required this.isSynced,
    required this.isDeleted,
    required this.updatedAt,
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
      ];
}
