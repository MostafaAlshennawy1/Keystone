import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;

import '../../features/tasks/data/models/task_model.dart';
import '../../features/tasks/domain/entities/task_entity.dart';

String _encodeTasksJson(List<Map<String, dynamic>> serializedTasks) {
  final payload = {
    'version': 2,
    'exportedAt': DateTime.now().toUtc().toIso8601String(),
    'tasks': serializedTasks,
  };
  return const JsonEncoder.withIndent('  ').convert(payload);
}

List<TaskModel> _decodeTasksJson(String rawJson) {
  final trimmed = rawJson.trim();
  if (trimmed.isEmpty) {
    throw const FormatException('Backup JSON is empty.');
  }

  final decoded = jsonDecode(trimmed);
  final List<dynamic> list;
  if (decoded is Map<String, dynamic> && decoded['tasks'] is List) {
    list = decoded['tasks'] as List<dynamic>;
  } else if (decoded is List) {
    list = decoded;
  } else {
    throw const FormatException(
      'Invalid backup format. Expected {"tasks": [...]} JSON.',
    );
  }

  final models = <TaskModel>[];
  for (final entry in list) {
    if (entry is! Map) continue;
    final model = TaskModel.fromJson(Map<String, dynamic>.from(entry));
    if (model.id.isNotEmpty && model.title.trim().isNotEmpty) {
      models.add(model.copyWith(isSynced: false));
    }
  }
  return models;
}

class BackupService {
  const BackupService();

  Future<String> exportTasksToJson(List<TaskEntity> tasks) {
    final serialized = tasks
        .where((t) => !t.isDeleted)
        .map((t) => TaskModel.fromEntity(t).toJson())
        .toList();
    return compute(_encodeTasksJson, serialized);
  }

  Future<List<TaskModel>> parseTasksFromJson(String rawJson) {
    return compute(_decodeTasksJson, rawJson);
  }
}
