import '../../focus/domain/entities/focus_session.dart';
import '../../tasks/domain/entities/task_entity.dart';

/// Supported export formats for Obsidian, Notion, and spreadsheet tools.
enum ExportFormat { markdown, csv }

/// Pure RFC 4180 CSV (formula-injection hardened) & Obsidian Markdown exporter.
abstract final class KeystoneExporter {
  /// Neutralizes Excel/Sheets formula injection (`=`, `+`, `-`, `@`, `\t`, `\r`).
  static String sanitizeCsvCell(String value) {
    if (value.isEmpty) return '';
    final first = value[0];
    if (first == '=' ||
        first == '+' ||
        first == '-' ||
        first == '@' ||
        first == '\t' ||
        first == '\r') {
      return "'$value";
    }
    return value;
  }

  static String escapeCsvField(String raw) {
    final safe = sanitizeCsvCell(raw);
    if (safe.contains(',') ||
        safe.contains('"') ||
        safe.contains('\n') ||
        safe.contains('\r')) {
      return '"${safe.replaceAll('"', '""')}"';
    }
    return safe;
  }

  static String exportTasksCsv(
    List<TaskEntity> tasks, {
    bool includeUtf8Bom = true,
  }) {
    final buf = StringBuffer();
    if (includeUtf8Bom) buf.write('\uFEFF');
    buf.writeln(
      'id,title,completed,priority,category,due_date,estimated_minutes,description,subtasks',
    );
    for (final t in tasks) {
      if (t.isDeleted) continue;
      final subs = t.subtasks
          .map(
            (s) =>
                '${s.isCompleted ? "[x]" : "[ ]"} ${s.title}${s.hasNote ? " (${s.note})" : ""}',
          )
          .join(' | ');
      buf.writeln(
        [
          escapeCsvField(t.id),
          escapeCsvField(t.title),
          t.isCompleted ? 'true' : 'false',
          t.priority.label,
          t.category.value,
          t.dueDate?.toIso8601String() ?? '',
          t.estimatedMinutes?.toString() ?? '',
          escapeCsvField(t.description ?? ''),
          escapeCsvField(subs),
        ].join(','),
      );
    }
    return buf.toString();
  }

  static String exportFocusSessionsCsv(
    List<FocusSession> sessions, {
    bool includeUtf8Bom = true,
  }) {
    final buf = StringBuffer();
    if (includeUtf8Bom) buf.write('\uFEFF');
    buf.writeln(
      'id,task_id,started_at,ended_at,planned_minutes,actual_minutes,status,quality,reflection_note',
    );
    for (final s in sessions) {
      if (s.isDeleted || s.isRunning) continue;
      buf.writeln(
        [
          escapeCsvField(s.id),
          escapeCsvField(s.taskId ?? ''),
          s.startedAt.toUtc().toIso8601String(),
          s.endedAt?.toUtc().toIso8601String() ?? '',
          s.plannedMinutes.toString(),
          s.actualMinutes.toString(),
          s.status,
          s.focusQuality ?? '',
          escapeCsvField(s.reflectionNote ?? ''),
        ].join(','),
      );
    }
    return buf.toString();
  }

  static String exportMarkdownReport({
    required String title,
    required List<TaskEntity> tasks,
    required List<FocusSession> sessions,
    DateTime? generatedAt,
  }) {
    final ts = (generatedAt ?? DateTime.now()).toUtc().toIso8601String();
    final activeTasks = tasks.where((t) => !t.isDeleted).toList();
    final doneSessions = sessions
        .where((s) => !s.isDeleted && !s.isRunning)
        .toList();
    final totalMinutes = doneSessions.fold<int>(
      0,
      (sum, s) => sum + s.actualMinutes,
    );

    final buf = StringBuffer()
      ..writeln('---')
      ..writeln('title: "$title"')
      ..writeln('generated_at: "$ts"')
      ..writeln('tasks: ${activeTasks.length}')
      ..writeln('focus_minutes: $totalMinutes')
      ..writeln('---')
      ..writeln()
      ..writeln('# $title')
      ..writeln()
      ..writeln('## Tasks');

    if (activeTasks.isEmpty) {
      buf.writeln('_No tasks in this range._');
    } else {
      for (final t in activeTasks) {
        final box = t.isCompleted ? '[x]' : '[ ]';
        final est = t.estimatedMinutes != null ? ' (~${t.estimatedMinutes}m)' : '';
        buf.writeln('- $box **${t.title}**$est · `${t.priority.label}`');
        if (t.description != null && t.description!.trim().isNotEmpty) {
          buf.writeln('  > ${t.description!.trim().replaceAll('\n', '\n  > ')}');
        }
        for (final s in t.subtasks) {
          final sb = s.isCompleted ? '[x]' : '[ ]';
          final note = s.hasNote ? ' — ${s.note}' : '';
          buf.writeln('  - $sb ${s.title}$note');
        }
      }
    }

    buf
      ..writeln()
      ..writeln('## Focus Sessions ($totalMinutes min total)');
    if (doneSessions.isEmpty) {
      buf.writeln('_No completed focus sessions in this range._');
    } else {
      for (final s in doneSessions) {
        final q = s.focusQuality != null ? ' · `${s.focusQuality}`' : '';
        final note =
            (s.reflectionNote != null && s.reflectionNote!.trim().isNotEmpty)
            ? ' — ${s.reflectionNote!.trim()}'
            : '';
        buf.writeln(
          '- `${s.startedAt.toLocal().toIso8601String().substring(0, 16)}` '
          '· ${s.actualMinutes}/${s.plannedMinutes}m (${s.status})$q$note',
        );
      }
    }
    return buf.toString();
  }
}
