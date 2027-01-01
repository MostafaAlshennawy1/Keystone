import 'dart:convert';

import '../../features/tasks/data/models/task_model.dart';
import '../../features/tasks/domain/entities/task_entity.dart';

/// How imported backup data should be combined with existing local tasks.
enum ImportMode { merge, replace }

/// Decoded Keystone backup payload supporting v3 and backward-compatible v2.
class BackupPayloadV3 {
  const BackupPayloadV3({
    required this.kind,
    required this.version,
    required this.exportedAt,
    required this.tasks,
    this.focusSessions = const [],
    this.proofEvents = const [],
    this.dailyPlan = const [],
    this.dailyStats = const [],
    this.streakFreezes = const [],
    this.unlocks = const [],
    this.habits = const [],
    this.habitLogs = const [],
    this.cfProblems = const [],
    this.cfSubmissions = const [],
  });

  final String kind;
  final int version;
  final DateTime exportedAt;
  final List<TaskModel> tasks;
  final List<Map<String, dynamic>> focusSessions;
  final List<Map<String, dynamic>> proofEvents;
  final List<Map<String, dynamic>> dailyPlan;
  final List<Map<String, dynamic>> dailyStats;
  final List<Map<String, dynamic>> streakFreezes;
  final List<Map<String, dynamic>> unlocks;
  final List<Map<String, dynamic>> habits;
  final List<Map<String, dynamic>> habitLogs;
  final List<Map<String, dynamic>> cfProblems;
  final List<Map<String, dynamic>> cfSubmissions;
}

/// Service for exporting, parsing, and merging Keystone v3 backups
/// (with backward compatibility for v2 backups and raw task lists).
class BackupV3Service {
  const BackupV3Service();

  static const String backupKind = 'keystone-backup';
  static const int currentVersion = 3;

  /// Exports tasks and optional companion tables in the Keystone v3 JSON format.
  String exportV3({
    required List<TaskEntity> tasks,
    List<Map<String, dynamic>> focusSessions = const [],
    List<Map<String, dynamic>> proofEvents = const [],
    List<Map<String, dynamic>> dailyPlan = const [],
    List<Map<String, dynamic>> dailyStats = const [],
    List<Map<String, dynamic>> streakFreezes = const [],
    List<Map<String, dynamic>> unlocks = const [],
    List<Map<String, dynamic>> habits = const [],
    List<Map<String, dynamic>> habitLogs = const [],
    List<Map<String, dynamic>> cfProblems = const [],
    List<Map<String, dynamic>> cfSubmissions = const [],
    DateTime? exportedAt,
  }) {
    final serializedTasks = tasks
        .where((t) => !t.isDeleted)
        .map((t) => TaskModel.fromEntity(t).toJson())
        .toList();

    final payload = <String, dynamic>{
      'kind': backupKind,
      'version': currentVersion,
      'exported_at': (exportedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'tasks': serializedTasks,
      'focus_sessions': focusSessions,
      'proof_events': proofEvents,
      'daily_plan': dailyPlan,
      'daily_stats': dailyStats,
      'streak_freezes': streakFreezes,
      'unlocks': unlocks,
      'habits': habits,
      'habit_logs': habitLogs,
      'cf_problems': cfProblems,
      'cf_submissions': cfSubmissions,
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Parses a v3 backup JSON string, a v2 backup object, or a raw task list.
  ///
  /// Imported tasks always have [TaskEntity.isSynced] reset to `false`.
  BackupPayloadV3 parse(String rawJson) {
    final trimmed = rawJson.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Backup JSON is empty.');
    }

    final decoded = jsonDecode(trimmed);

    if (decoded is List) {
      return BackupPayloadV3(
        kind: backupKind,
        version: 2,
        exportedAt: DateTime.now().toUtc(),
        tasks: _parseTaskList(decoded),
      );
    }

    if (decoded is Map<String, dynamic>) {
      if (decoded['tasks'] is! List) {
        throw const FormatException(
          'Invalid backup format. Expected {"tasks": [...]} JSON.',
        );
      }

      final version = _parseVersion(decoded['version']);
      final exportedAtRaw = decoded['exported_at'] ?? decoded['exportedAt'];
      final exportedAt = exportedAtRaw is String
          ? (DateTime.tryParse(exportedAtRaw)?.toUtc() ??
                DateTime.now().toUtc())
          : DateTime.now().toUtc();

      return BackupPayloadV3(
        kind: (decoded['kind'] as String?) ?? backupKind,
        version: version,
        exportedAt: exportedAt,
        tasks: _parseTaskList(decoded['tasks'] as List<dynamic>),
        focusSessions: _parseMapList(decoded['focus_sessions']),
        proofEvents: _parseMapList(decoded['proof_events']),
        dailyPlan: _parseMapList(decoded['daily_plan']),
        dailyStats: _parseMapList(decoded['daily_stats']),
        streakFreezes: _parseMapList(decoded['streak_freezes']),
        unlocks: _parseMapList(decoded['unlocks']),
        habits: _parseMapList(decoded['habits']),
        habitLogs: _parseMapList(decoded['habit_logs']),
        cfProblems: _parseMapList(decoded['cf_problems']),
        cfSubmissions: _parseMapList(decoded['cf_submissions']),
      );
    }

    throw const FormatException(
      'Invalid backup format. Expected JSON object or task array.',
    );
  }

  /// Merges [incoming] tasks into [existing] according to [mode].
  ///
  /// On [ImportMode.merge]:
  /// - Preserves task IDs.
  /// - Resolves conflicts with Last-Write-Wins (LWW) by `updatedAt`.
  /// - Never un-completes history: if an existing task is completed, an
  ///   incoming uncompleted revision will not mark it incomplete.
  ///
  /// On [ImportMode.replace]:
  /// - Replaces existing tasks with [incoming] tasks, preserving IDs.
  List<TaskModel> mergeTasks(
    List<TaskEntity> existing,
    List<TaskEntity> incoming,
    ImportMode mode,
  ) {
    if (mode == ImportMode.replace) {
      final replaced = <String, TaskModel>{};
      for (final task in incoming) {
        final model = TaskModel.fromEntity(task).copyWith(isSynced: false);
        final prev = replaced[model.id];
        if (prev == null ||
            !model.updatedAt.toUtc().isBefore(prev.updatedAt.toUtc())) {
          replaced[model.id] = model;
        }
      }
      return replaced.values.toList();
    }

    final merged = <String, TaskModel>{
      for (final task in existing) task.id: TaskModel.fromEntity(task),
    };

    for (final rawIncoming in incoming) {
      final incomingModel = TaskModel.fromEntity(
        rawIncoming,
      ).copyWith(isSynced: false);
      final current = merged[incomingModel.id];

      if (current == null) {
        merged[incomingModel.id] = incomingModel;
        continue;
      }

      final incomingTime = incomingModel.updatedAt.toUtc();
      final currentTime = current.updatedAt.toUtc();
      final incomingIsNewerOrEqual = !incomingTime.isBefore(currentTime);

      if (incomingIsNewerOrEqual) {
        if (current.isCompleted && !incomingModel.isCompleted) {
          merged[incomingModel.id] = incomingModel.copyWith(
            isCompleted: true,
            completedAt: current.completedAt ?? incomingModel.completedAt,
          );
        } else {
          merged[incomingModel.id] = incomingModel;
        }
      }
    }

    return merged.values.toList();
  }

  List<TaskModel> _parseTaskList(List<dynamic> list) {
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

  List<Map<String, dynamic>> _parseMapList(dynamic raw) {
    if (raw is! List) return const [];
    final result = <Map<String, dynamic>>[];
    for (final entry in raw) {
      if (entry is Map) {
        result.add(Map<String, dynamic>.from(entry));
      }
    }
    return result;
  }

  int _parseVersion(dynamic raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw) ?? 2;
    return 2;
  }
}
