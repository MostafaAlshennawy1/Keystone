import 'package:intl/intl.dart';

final DateFormat _dueTimeFormat = DateFormat('h:mm a');
final DateFormat _sameYearDateFormat = DateFormat('MMM d');
final DateFormat _otherYearDateFormat = DateFormat('MMM d, y');

/// Returns `true` when [dueDate] carries an explicit local time of day
/// (i.e. local hour or minute is non-zero).
bool hasExplicitTime(DateTime? dueDate) {
  if (dueDate == null) return false;
  final local = dueDate.toLocal();
  return local.hour != 0 || local.minute != 0;
}

/// Formats the local time of day for [dueDate] (e.g. `2:30 PM`).
String formatDueTime(DateTime dueDate) {
  return _dueTimeFormat.format(dueDate.toLocal());
}

/// Formats a concise due label such as `Today · 2:30 PM`, `Tomorrow`,
/// or `Dec 25 · 2:30 PM`. Falls back to date-only when [hasExplicitTime] is
/// `false`.
String formatDueLabel(DateTime dueDate, {DateTime? now}) {
  final localDue = dueDate.toLocal();
  final localNow = (now ?? DateTime.now()).toLocal();

  final diffDays = DateTime.utc(localDue.year, localDue.month, localDue.day)
      .difference(DateTime.utc(localNow.year, localNow.month, localNow.day))
      .inDays;

  final String datePart;
  if (diffDays == 0) {
    datePart = 'Today';
  } else if (diffDays == 1) {
    datePart = 'Tomorrow';
  } else if (diffDays == -1) {
    datePart = 'Yesterday';
  } else if (localDue.year == localNow.year) {
    datePart = _sameYearDateFormat.format(localDue);
  } else {
    datePart = _otherYearDateFormat.format(localDue);
  }

  if (hasExplicitTime(localDue)) {
    return '$datePart · ${formatDueTime(localDue)}';
  }
  return datePart;
}

/// Returns `true` when an uncompleted task's [dueDate] is in the past.
///
/// For timed tasks ([hasExplicitTime] is `true`), compares the exact local
/// instant against [now]. For date-only tasks, compares calendar dates so the
/// task remains due through the end of that day.
bool isTaskOverdue(
  DateTime? dueDate, {
  required bool isCompleted,
  DateTime? now,
}) {
  if (isCompleted || dueDate == null) return false;
  final localDue = dueDate.toLocal();
  final localNow = (now ?? DateTime.now()).toLocal();

  if (hasExplicitTime(localDue)) {
    return localDue.isBefore(localNow);
  }

  final today = DateTime(localNow.year, localNow.month, localNow.day);
  final dueDay = DateTime(localDue.year, localDue.month, localDue.day);
  return dueDay.isBefore(today);
}
