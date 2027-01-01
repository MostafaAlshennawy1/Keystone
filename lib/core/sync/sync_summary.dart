/// Outcome of synchronizing a single local table.
class TableSyncOutcome {
  const TableSyncOutcome({
    required this.table,
    required this.label,
    this.pushed = 0,
    this.pulled = 0,
    this.error,
  });

  final String table;
  final String label;
  final int pushed;
  final int pulled;
  final String? error;

  bool get hasError => error != null && error!.isNotEmpty;
  int get totalChanges => pushed + pulled;

  /// Plain-word display labels keyed by SQLite/Supabase table name.
  static const Map<String, String> labels = {
    'tasks': 'tasks',
    'focus_sessions': 'focus blocks',
    'proof_events': 'proofs',
    'daily_plan': 'daily plan',
    'unlocks': 'unlocks',
    'habits': 'habits',
    'habit_logs': 'habit logs',
    'daily_stats': 'daily stats',
    'streak_freezes': 'streak freezes',
    'cf_problems': 'Codeforces data',
    'cf_submissions': 'Codeforces data',
  };

  /// Returns the human-friendly label for [tableName].
  static String labelFor(String tableName) => labels[tableName] ?? tableName;

  Map<String, Object?> toJson() => {
    'table': table,
    'label': label,
    'pushed': pushed,
    'pulled': pulled,
    if (error != null) 'error': error,
  };

  factory TableSyncOutcome.fromJson(Map<String, dynamic> json) {
    final table = (json['table'] as String?) ?? '';
    return TableSyncOutcome(
      table: table,
      label: (json['label'] as String?) ?? labelFor(table),
      pushed: (json['pushed'] as num?)?.toInt() ?? 0,
      pulled: (json['pulled'] as num?)?.toInt() ?? 0,
      error: json['error'] as String?,
    );
  }
}

/// Summary of a full sync pass across tasks and companion tables.
class FullSyncSummary {
  const FullSyncSummary({required this.completedAt, required this.outcomes});

  final DateTime completedAt;
  final List<TableSyncOutcome> outcomes;

  int get totalPushed =>
      outcomes.fold<int>(0, (sum, outcome) => sum + outcome.pushed);

  int get totalPulled =>
      outcomes.fold<int>(0, (sum, outcome) => sum + outcome.pulled);

  bool get hasErrors => outcomes.any((outcome) => outcome.hasError);

  Map<String, Object?> toJson() => {
    'completed_at': completedAt.toUtc().toIso8601String(),
    'outcomes': outcomes.map((outcome) => outcome.toJson()).toList(),
  };

  factory FullSyncSummary.fromJson(Map<String, dynamic> json) {
    final completedRaw = json['completed_at'] as String?;
    final parsedDate = completedRaw == null
        ? null
        : DateTime.tryParse(completedRaw)?.toUtc();
    final rawOutcomes = json['outcomes'];
    final outcomes = <TableSyncOutcome>[];
    if (rawOutcomes is List) {
      for (final item in rawOutcomes) {
        if (item is Map<String, dynamic>) {
          outcomes.add(TableSyncOutcome.fromJson(item));
        } else if (item is Map) {
          outcomes.add(
            TableSyncOutcome.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    return FullSyncSummary(
      completedAt: parsedDate ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      outcomes: outcomes,
    );
  }

  /// Renders a concise, plain-word sentence describing the sync result.
  ///
  /// Examples:
  /// - `"Everything up to date"`
  /// - `"Synced 3 tasks and 2 focus blocks"`
  /// - `"Synced tasks; unlocks failed (timeout)"`
  String toPlainWords() {
    if (outcomes.isEmpty) return 'Everything up to date';

    final aggregatedChanges = <String, int>{};
    final failedByLabel = <String, String>{};

    for (final outcome in outcomes) {
      if (outcome.hasError) {
        failedByLabel.putIfAbsent(outcome.label, () => outcome.error!);
      }
      if (outcome.totalChanges > 0) {
        aggregatedChanges[outcome.label] =
            (aggregatedChanges[outcome.label] ?? 0) + outcome.totalChanges;
      }
    }

    if (aggregatedChanges.isEmpty && failedByLabel.isEmpty) {
      return 'Everything up to date';
    }

    final parts = <String>[];

    if (failedByLabel.isEmpty) {
      final counted = aggregatedChanges.entries
          .map((e) => '${e.value} ${_pluralizeLabel(e.key, e.value)}')
          .toList();
      parts.add('Synced ${_joinList(counted)}');
    } else {
      if (aggregatedChanges.isNotEmpty) {
        parts.add('Synced ${_joinList(aggregatedChanges.keys.toList())}');
      }
      final failurePhrases = failedByLabel.entries
          .map((e) => '${e.key} failed (${e.value})')
          .toList();
      parts.add(failurePhrases.join('; '));
    }

    return parts.join('; ');
  }

  static String _pluralizeLabel(String label, int count) {
    if (count != 1) return label;
    return switch (label) {
      'tasks' => 'task',
      'focus blocks' => 'focus block',
      'proofs' => 'proof',
      'unlocks' => 'unlock',
      'streak freezes' => 'streak freeze',
      _ => label,
    };
  }

  static String _joinList(List<String> items) {
    if (items.length <= 1) return items.join();
    if (items.length == 2) return '${items[0]} and ${items[1]}';
    return '${items.sublist(0, items.length - 1).join(', ')}, and ${items.last}';
  }
}
