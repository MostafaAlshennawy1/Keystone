import 'package:flutter/material.dart';

import '../../../../core/database/local_database.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/feedback/keystone_haptics.dart';
import '../../../tasks/domain/entities/task_entity.dart';

enum RitualMode { morning, evening }

/// Monochrome Bone/Carbon bottom sheet for morning planning and evening
/// reflection rituals.
class DailyRitualSheet extends StatefulWidget {
  const DailyRitualSheet({
    super.key,
    required this.mode,
    required this.tasks,
    required this.focusedMinutesToday,
    required this.dailyGoalMinutes,
    this.onAssignTopTask,
  });

  final RitualMode mode;
  final List<TaskEntity> tasks;
  final int focusedMinutesToday;
  final int dailyGoalMinutes;
  final ValueChanged<TaskEntity>? onAssignTopTask;

  static const String lastNoteSettingKey = 'ritual.last_note';
  static const String lastMorningDateSettingKey = 'ritual.last_morning_date';
  static const String lastEveningDateSettingKey = 'ritual.last_evening_date';

  static Future<void> show(
    BuildContext context, {
    required RitualMode mode,
    required List<TaskEntity> tasks,
    required int focusedMinutesToday,
    required int dailyGoalMinutes,
    ValueChanged<TaskEntity>? onAssignTopTask,
  }) {
    final theme = Theme.of(context);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DailyRitualSheet(
        mode: mode,
        tasks: tasks,
        focusedMinutesToday: focusedMinutesToday,
        dailyGoalMinutes: dailyGoalMinutes,
        onAssignTopTask: onAssignTopTask,
      ),
    );
  }

  @override
  State<DailyRitualSheet> createState() => _DailyRitualSheetState();
}

class _DailyRitualSheetState extends State<DailyRitualSheet> {
  static const int _estimatedMinutesPerBlock = 50;

  final TextEditingController _noteController = TextEditingController();
  final Set<String> _assignedIds = <String>{};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.mode == RitualMode.evening) {
      _loadLastNote();
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadLastNote() async {
    if (!sl.isRegistered<LocalDatabase>()) return;
    try {
      final saved = await sl<LocalDatabase>().getSetting(
        DailyRitualSheet.lastNoteSettingKey,
      );
      if (!mounted || saved == null || saved.isEmpty) return;
      if (_noteController.text.isEmpty) {
        _noteController.text = saved;
      }
    } catch (_) {}
  }

  Future<void> _completeRitual() async {
    if (_saving) return;
    setState(() => _saving = true);
    final todayKey = _formatDayKey(DateTime.now());
    if (sl.isRegistered<LocalDatabase>()) {
      try {
        final db = sl<LocalDatabase>();
        if (widget.mode == RitualMode.morning) {
          await db.setSetting(
            DailyRitualSheet.lastMorningDateSettingKey,
            todayKey,
          );
        } else {
          await db.setSetting(
            DailyRitualSheet.lastEveningDateSettingKey,
            todayKey,
          );
          await db.setSetting(
            DailyRitualSheet.lastNoteSettingKey,
            _noteController.text.trim(),
          );
        }
      } catch (_) {}
    }
    await KeystoneHaptics.success();
    if (!mounted) return;
    Navigator.of(context).maybePop();
  }

  void _assignTask(TaskEntity task) {
    if (_assignedIds.contains(task.id)) return;
    KeystoneHaptics.light();
    setState(() => _assignedIds.add(task.id));
    widget.onAssignTopTask?.call(task);
  }

  static String _formatDayKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final isMorning = widget.mode == RitualMode.morning;
    final now = DateTime.now();

    final unfinishedTasks = widget.tasks
        .where((task) => !task.isDeleted && !task.isCompleted)
        .toList(growable: false);
    final completedTodayTasks = widget.tasks
        .where(
          (task) =>
              !task.isDeleted &&
              task.isCompleted &&
              (task.completedAt == null || _isSameDay(task.completedAt!, now)),
        )
        .toList(growable: false);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.82,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 36,
                  height: 3,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Row(
                  children: [
                    Icon(
                      isMorning
                          ? Icons.wb_sunny_outlined
                          : Icons.nightlight_outlined,
                      size: 18,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isMorning ? 'MORNING RITUAL' : 'EVENING RITUAL',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isMorning
                                ? 'Choose what matters today'
                                : 'Close the day with clarity',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: theme.dividerColor),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: isMorning
                      ? _buildMorningBody(theme, scheme, unfinishedTasks)
                      : _buildEveningBody(theme, scheme, completedTodayTasks),
                ),
              ),
              Divider(height: 1, color: theme.dividerColor),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: FilledButton(
                  key: Key(
                    isMorning
                        ? 'ritual_morning_done_button'
                        : 'ritual_evening_done_button',
                  ),
                  onPressed: _saving ? null : _completeRitual,
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    isMorning ? 'START DAY' : 'SAVE REFLECTION',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMorningBody(
    ThemeData theme,
    ColorScheme scheme,
    List<TaskEntity> unfinishedTasks,
  ) {
    final estimatedMinutes = unfinishedTasks.length * _estimatedMinutesPerBlock;
    final exceedsGoal =
        widget.dailyGoalMinutes > 0 &&
        estimatedMinutes > widget.dailyGoalMinutes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (exceedsGoal) ...[
          Container(
            key: const Key('ritual_over_goal_warning'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.onSurface.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: scheme.onSurface,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Planned blocks (~${estimatedMinutes}m) exceed your '
                    '${widget.dailyGoalMinutes}m daily goal. Pull only your '
                    'top priorities into today.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        Text(
          'CARRY-OVER & OPEN (${unfinishedTasks.length})',
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 10),
        if (unfinishedTasks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              'Clean slate. No open tasks waiting.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          )
        else
          for (final task in unfinishedTasks) ...[
            _MorningTaskTile(
              task: task,
              isAssigned: _assignedIds.contains(task.id),
              onAssign: widget.onAssignTopTask == null
                  ? null
                  : () => _assignTask(task),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  Widget _buildEveningBody(
    ThemeData theme,
    ColorScheme scheme,
    List<TaskEntity> completedTodayTasks,
  ) {
    final goal = widget.dailyGoalMinutes;
    final progress = goal > 0
        ? (widget.focusedMinutesToday / goal).clamp(0.0, 1.0)
        : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _StatTile(
                label: 'COMPLETED',
                value: '${completedTodayTasks.length}',
                subtitle: 'tasks today',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatTile(
                label: 'FOCUSED',
                value: '${widget.focusedMinutesToday}m',
                subtitle: goal > 0 ? 'of ${goal}m goal' : 'today',
              ),
            ),
          ],
        ),
        if (goal > 0) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: scheme.outlineVariant,
              valueColor: AlwaysStoppedAnimation<Color>(scheme.primary),
            ),
          ),
        ],
        const SizedBox(height: 18),
        Text(
          'REFLECTION NOTE',
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('ritual_reflection_field'),
          controller: _noteController,
          maxLines: 4,
          minLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'What went well? What carries into tomorrow?',
          ),
        ),
        if (completedTodayTasks.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            'DONE TODAY (${completedTodayTasks.length})',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 8),
          for (final task in completedTodayTasks.take(6))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurface,
                        decoration: TextDecoration.lineThrough,
                        decorationColor: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _MorningTaskTile extends StatelessWidget {
  const _MorningTaskTile({
    required this.task,
    required this.isAssigned,
    this.onAssign,
  });

  final TaskEntity task;
  final bool isAssigned;
  final VoidCallback? onAssign;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isAssigned ? scheme.primary : scheme.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  task.priority.label.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 10,
                    letterSpacing: 0.9,
                  ),
                ),
              ],
            ),
          ),
          if (onAssign != null) ...[
            const SizedBox(width: 10),
            TextButton.icon(
              key: Key('ritual_assign_${task.id}'),
              onPressed: isAssigned ? null : onAssign,
              style: TextButton.styleFrom(
                foregroundColor: isAssigned
                    ? scheme.onSurfaceVariant
                    : scheme.primary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                  side: BorderSide(
                    color: isAssigned ? scheme.outlineVariant : scheme.primary,
                  ),
                ),
              ),
              icon: Icon(
                isAssigned ? Icons.check_rounded : Icons.add_rounded,
                size: 14,
              ),
              label: Text(
                isAssigned ? 'ADDED' : 'PLAN',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.subtitle,
  });

  final String label;
  final String value;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: theme.textTheme.headlineSmall?.copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
