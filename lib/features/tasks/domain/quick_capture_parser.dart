import 'entities/task_entity.dart';

/// Structured output parsed offline from a single Quick Capture line.
class ParsedQuickCapture {
  const ParsedQuickCapture({
    required this.title,
    this.priority = TaskPriority.medium,
    this.category = TaskCategory.general,
    this.dueDate,
    this.estimatedMinutes,
    this.matchedTokens = const [],
  });

  final String title;
  final TaskPriority priority;
  final TaskCategory category;
  final DateTime? dueDate;
  final int? estimatedMinutes;
  final List<String> matchedTokens;
}

/// Deterministic offline natural-language parser supporting English and Arabic
/// tokens (`!1/!2/!3`, `#study/#work/...`, `~30m/~1h`, `today/اليوم`,
/// `tomorrow/بكرة/غدا`, `6pm`/`18:30`).
abstract final class QuickCaptureParser {
  static ParsedQuickCapture parse(String raw, {DateTime? now}) {
    final anchor = (now ?? DateTime.now()).toLocal();
    final matched = <String>[];
    var text = raw.trim();

    var priority = TaskPriority.medium;
    var category = TaskCategory.general;
    int? estimatedMinutes;
    DateTime? datePart;
    int? hour;
    int? minute;

    // 1. Priority: !1 / !high, !2 / !med / !medium, !3 / !low
    final prioRe = RegExp(
      r'(?:^|\s)(!(?:1|2|3|high|med|medium|low))(?=\s|$)',
      caseSensitive: false,
    );
    text = text.replaceAllMapped(prioRe, (m) {
      final token = m.group(1)!.toLowerCase();
      matched.add(m.group(1)!);
      if (token == '!1' || token == '!high') {
        priority = TaskPriority.high;
      } else if (token == '!2' || token == '!med' || token == '!medium') {
        priority = TaskPriority.medium;
      } else {
        priority = TaskPriority.low;
      }
      return ' ';
    });

    // 2. Category tag: #work, #study, #personal, #urgent, #general
    final catRe = RegExp(
      r'(?:^|\s)(#(work|study|personal|urgent|general))(?=\s|$)',
      caseSensitive: false,
    );
    text = text.replaceAllMapped(catRe, (m) {
      matched.add(m.group(1)!);
      category = TaskCategory.fromString(m.group(2)!);
      return ' ';
    });

    // 3. Estimated minutes: ~30m, ~1h, ~90m, ~1.5h
    final estRe = RegExp(
      r'(?:^|\s)(~(\d+(?:\.\d+)?)(h|m))(?=\s|$)',
      caseSensitive: false,
    );
    text = text.replaceAllMapped(estRe, (m) {
      matched.add(m.group(1)!);
      final value = double.tryParse(m.group(2)!) ?? 0;
      final unit = m.group(3)!.toLowerCase();
      final mins = (unit == 'h' ? value * 60 : value).round();
      if (mins > 0 && mins <= 600) {
        estimatedMinutes = mins;
      }
      return ' ';
    });

    // 4. Relative day (English + Arabic)
    final todayRe = RegExp(
      r'(?:^|\s)(today|اليوم)(?=\s|$)',
      caseSensitive: false,
    );
    text = text.replaceAllMapped(todayRe, (m) {
      matched.add(m.group(1)!);
      datePart = DateTime(anchor.year, anchor.month, anchor.day);
      return ' ';
    });

    final tomorrowRe = RegExp(
      r'(?:^|\s)(tomorrow|tmr|بكرة|بكره|غدا|غداً)(?=\s|$)',
      caseSensitive: false,
    );
    text = text.replaceAllMapped(tomorrowRe, (m) {
      matched.add(m.group(1)!);
      datePart = DateTime(anchor.year, anchor.month, anchor.day + 1);
      return ' ';
    });

    // 5. Time: 6pm, 6:30pm, 18:00, 9am
    final timeRe = RegExp(
      r'(?:^|\s)((\d{1,2})(?::(\d{2}))?\s*(am|pm)?)(?=\s|$)',
      caseSensitive: false,
    );
    text = text.replaceAllMapped(timeRe, (m) {
      final meridiem = m.group(4)?.toLowerCase();
      final hasColon = m.group(3) != null;
      // Only treat bare numbers as times if they include am/pm or ':MM'.
      if (!hasColon && meridiem == null) return m.group(0)!;
      var h = int.tryParse(m.group(2)!) ?? -1;
      final min = int.tryParse(m.group(3) ?? '0') ?? 0;
      if (h < 0 || h > 23 || min < 0 || min > 59) return m.group(0)!;
      if (meridiem == 'pm' && h < 12) h += 12;
      if (meridiem == 'am' && h == 12) h = 0;
      matched.add(m.group(1)!.trim());
      hour = h;
      minute = min;
      return ' ';
    });

    DateTime? dueDate;
    if (datePart != null || hour != null) {
      final base = datePart ?? DateTime(anchor.year, anchor.month, anchor.day);
      dueDate = DateTime(
        base.year,
        base.month,
        base.day,
        hour ?? 0,
        minute ?? 0,
      );
      if (datePart == null && hour != null && dueDate.isBefore(anchor)) {
        dueDate = dueDate.add(const Duration(days: 1));
      }
    }

    final cleaned = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return ParsedQuickCapture(
      title: cleaned.isEmpty ? raw.trim() : cleaned,
      priority: priority,
      category: category,
      dueDate: dueDate,
      estimatedMinutes: estimatedMinutes,
      matchedTokens: matched,
    );
  }
}
