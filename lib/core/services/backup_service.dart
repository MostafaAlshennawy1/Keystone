import 'dart:convert';
import 'dart:isolate';

import '../../features/tasks/data/models/task_model.dart';
import '../../features/tasks/domain/entities/task_entity.dart';

class BackupService {
  const BackupService();

  Future<String> exportTasksToJson(List<TaskEntity> tasks) async {
    return Isolate.run(() {
      final payload = {
        'version': 2,
        'exportedAt': DateTime.now().toUtc().toIso8601String(),
        'tasks': tasks
            .where((t) => !t.isDeleted)
            .map((t) => TaskModel.fromEntity(t).toJson())
            .toList(),
      };
      return const JsonEncoder.withIndent('  ').convert(payload);
    });
  }

  Future<List<TaskModel>> parseTasksFromJson(String rawJson) async {
    return Isolate.run(() {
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
    });
  }
}
