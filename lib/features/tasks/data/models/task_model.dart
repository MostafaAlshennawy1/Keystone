import '../../domain/entities/task_entity.dart';

/// Data-layer task model supporting SQLite map and REST JSON serialization.
class TaskModel extends TaskEntity {
  const TaskModel({
    required super.id,
    required super.title,
    super.description,
    required super.priority,
    super.dueDate,
    required super.isCompleted,
    required super.isSynced,
    required super.isDeleted,
    required super.updatedAt,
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
    );
  }

  factory TaskModel.fromMap(Map<String, dynamic> map) {
    final rawDueDate = map['due_date'] as String?;
    return TaskModel(
      id: map['id'] as String,
      title: map['title'] as String,
      description: map['description'] as String?,
      priority: TaskPriority.fromInt((map['priority'] as num).toInt()),
      dueDate: rawDueDate != null ? DateTime.parse(rawDueDate).toUtc() : null,
      isCompleted: (map['is_completed'] as num?)?.toInt() == 1,
      isSynced: (map['is_synced'] as num?)?.toInt() == 1,
      isDeleted: (map['is_deleted'] as num?)?.toInt() == 1,
      updatedAt: DateTime.parse(map['updated_at'] as String).toUtc(),
    );
  }

  factory TaskModel.fromJson(Map<String, dynamic> json) {
    final rawDueDate = json['due_date'] as String?;
    return TaskModel(
      id: json['id'] as String,
      title: json['title'] as String,
      description: json['description'] as String?,
      priority: TaskPriority.fromInt((json['priority'] as num?)?.toInt() ?? 0),
      dueDate: rawDueDate != null ? DateTime.parse(rawDueDate).toUtc() : null,
      isCompleted: json['is_completed'] as bool? ?? false,
      isSynced: true,
      isDeleted: false,
      updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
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
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'priority': priority.value,
      'due_date': dueDate?.toUtc().toIso8601String(),
      'is_completed': isCompleted ? 1 : 0,
      'is_synced': isSynced ? 1 : 0,
      'is_deleted': isDeleted ? 1 : 0,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'priority': priority.value,
      'due_date': dueDate?.toUtc().toIso8601String(),
      'is_completed': isCompleted,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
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
    );
  }
}
