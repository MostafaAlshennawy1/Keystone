import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/theme/liquid_glass.dart';
import '../../domain/entities/task_entity.dart';
import '../../domain/task_due_time.dart';
import '../cubit/tasks_cubit.dart';

/// Liquid Glass modal bottom sheet for creating a new task or editing an
/// existing one.
class TaskFormBottomSheet extends StatefulWidget {
  const TaskFormBottomSheet({super.key, this.initialTask});

  final TaskEntity? initialTask;

  /// Presents [TaskFormBottomSheet] while preserving access to [TasksCubit].
  static Future<void> show(BuildContext context, {TaskEntity? initialTask}) {
    final tasksCubit = context.read<TasksCubit>();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BlocProvider.value(
        value: tasksCubit,
        child: TaskFormBottomSheet(initialTask: initialTask),
      ),
    );
  }

  @override
  State<TaskFormBottomSheet> createState() => _TaskFormBottomSheetState();
}

class _TaskFormBottomSheetState extends State<TaskFormBottomSheet> {
  static final DateFormat _dueDateFormat = DateFormat.yMMMd();
  static const Uuid _uuid = Uuid();
  static const List<(int?, String)> _reminderOptions = [
    (null, 'Off'),
    (0, 'At due time'),
    (15, '15m before'),
    (60, '1h before'),
    (1440, '1d before'),
  ];

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  final TextEditingController _subtaskController = TextEditingController();
  late TaskPriority _priority;
  late TaskCategory _category;
  late TaskRecurrence _recurrence;
  DateTime? _dueDate;
  bool _hasTime = false;
  int? _reminderMinutes;
  late List<SubTask> _subtasks;
  bool _isSubmitting = false;
  String? _errorMessage;

  bool get _isEditing => widget.initialTask != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialTask;
    _titleController = TextEditingController(text: initial?.title ?? '');
    _descriptionController = TextEditingController(
      text: initial?.description ?? '',
    );
    _priority = initial?.priority ?? TaskPriority.medium;
    _category = initial?.category ?? TaskCategory.general;
    _recurrence = initial?.recurrence ?? TaskRecurrence.none;
    _dueDate = initial?.dueDate?.toLocal();
    _hasTime = hasExplicitTime(_dueDate);
    _reminderMinutes = initial?.reminderMinutes;
    _subtasks = List<SubTask>.from(initial?.subtasks ?? const []);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _subtaskController.dispose();
    super.dispose();
  }

  void _addSubtask() {
    final text = _subtaskController.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _subtasks.add(SubTask(id: _uuid.v4(), title: text));
      _subtaskController.clear();
    });
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final initialDate = _dueDate?.toLocal() ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null && mounted) {
      setState(() {
        final existing = _dueDate?.toLocal();
        if (_hasTime && existing != null) {
          _dueDate = DateTime(
            picked.year,
            picked.month,
            picked.day,
            existing.hour,
            existing.minute,
          );
        } else {
          _dueDate = DateTime(picked.year, picked.month, picked.day);
          _hasTime = false;
        }
      });
    }
  }

  void _setQuickDueDate(int daysFromToday) {
    final now = DateTime.now();
    final target = now.add(Duration(days: daysFromToday));
    setState(() {
      final existing = _dueDate?.toLocal();
      if (_hasTime && existing != null) {
        _dueDate = DateTime(
          target.year,
          target.month,
          target.day,
          existing.hour,
          existing.minute,
        );
      } else {
        _dueDate = DateTime(target.year, target.month, target.day);
        _hasTime = false;
      }
    });
  }

  Future<void> _pickDueTime() async {
    final current = _dueDate?.toLocal();
    if (current == null) return;
    final initialTime = _hasTime
        ? TimeOfDay(hour: current.hour, minute: current.minute)
        : TimeOfDay.fromDateTime(DateTime.now());
    final picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );
    if (picked != null && mounted) {
      setState(() {
        _dueDate = DateTime(
          current.year,
          current.month,
          current.day,
          picked.hour,
          picked.minute,
        );
        _hasTime = hasExplicitTime(_dueDate);
      });
    }
  }

  void _clearDueTime() {
    final current = _dueDate?.toLocal();
    if (current == null) return;
    setState(() {
      _dueDate = DateTime(current.year, current.month, current.day);
      _hasTime = false;
    });
  }

  bool _isQuickDateSelected(int daysFromToday) {
    final due = _dueDate?.toLocal();
    if (due == null) return false;
    final now = DateTime.now();
    final target = DateTime(now.year, now.month, now.day + daysFromToday);
    return due.year == target.year &&
        due.month == target.month &&
        due.day == target.day;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false) || _isSubmitting) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final title = _titleController.text.trim();
    final rawDescription = _descriptionController.text.trim();
    final description = rawDescription.isEmpty ? null : rawDescription;
    final cubit = context.read<TasksCubit>();
    final initial = widget.initialTask;
    final effectiveReminder = _dueDate == null ? null : _reminderMinutes;

    try {
      final bool success;
      if (initial == null) {
        success = await cubit.createTask(
          title: title,
          description: description,
          priority: _priority,
          dueDate: _dueDate,
          category: _category,
          recurrence: _recurrence,
          subtasks: _subtasks,
          reminderMinutes: effectiveReminder,
        );
      } else {
        success = await cubit.updateTask(
          initial.copyWith(
            title: title,
            description: description,
            clearDescription: description == null,
            priority: _priority,
            dueDate: _dueDate,
            clearDueDate: _dueDate == null,
            category: _category,
            recurrence: _recurrence,
            subtasks: _subtasks,
            reminderMinutes: effectiveReminder,
            clearReminderMinutes: effectiveReminder == null,
          ),
        );
      }

      if (!mounted) return;
      if (success) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _errorMessage = 'Could not save task. Please try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          color: isDark ? const Color(0xFF141416) : const Color(0xFFFFFFFF),
          border: Border(
            top: BorderSide(
              color: isDark
                  ? const Color(0xFF26262A)
                  : const Color(0xFFE2DDD3),
            ),
          ),
        ),
        child: Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
            child: SingleChildScrollView(
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.35,
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _isEditing ? 'Edit Task' : 'New Task',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 12),
                      GlassContainer(
                        enableBlur: false,
                        borderRadius: 14,
                        tintColor: colorScheme.error,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 18,
                              color: colorScheme.error,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _titleController,
                      textInputAction: TextInputAction.next,
                      autofocus: !_isEditing,
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        hintText: 'What needs to be done?',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter a task title.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _descriptionController,
                      minLines: 2,
                      maxLines: 4,
                      textInputAction: TextInputAction.newline,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
                        hintText: 'Add details or notes...',
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Priority',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<TaskPriority>(
                      segments: const [
                        ButtonSegment<TaskPriority>(
                          value: TaskPriority.low,
                          icon: Icon(Icons.arrow_downward_rounded, size: 16),
                          label: Text('Low'),
                        ),
                        ButtonSegment<TaskPriority>(
                          value: TaskPriority.medium,
                          icon: Icon(Icons.drag_handle_rounded, size: 16),
                          label: Text('Medium'),
                        ),
                        ButtonSegment<TaskPriority>(
                          value: TaskPriority.high,
                          icon: Icon(Icons.priority_high_rounded, size: 16),
                          label: Text('High'),
                        ),
                      ],
                      selected: {_priority},
                      onSelectionChanged: (selection) {
                        setState(() {
                          _priority = selection.first;
                        });
                      },
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Category',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: TaskCategory.values.map((c) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _QuickDatePill(
                              label: c.label,
                              isSelected: _category == c,
                              onTap: () => setState(() => _category = c),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _QuickDatePill(
                          label: 'Today',
                          isSelected: _isQuickDateSelected(0),
                          onTap: () => _setQuickDueDate(0),
                        ),
                        _QuickDatePill(
                          label: 'Tomorrow',
                          isSelected: _isQuickDateSelected(1),
                          onTap: () => _setQuickDueDate(1),
                        ),
                        _QuickDatePill(
                          label: 'Next Week',
                          isSelected: _isQuickDateSelected(7),
                          onTap: () => _setQuickDueDate(7),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickDueDate,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 46),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: const Icon(
                              Icons.calendar_today_outlined,
                              size: 18,
                            ),
                            label: Text(
                              _dueDate != null
                                  ? 'Due ${_dueDateFormat.format(_dueDate!.toLocal())}'
                                  : 'Set due date',
                            ),
                          ),
                        ),
                        if (_dueDate != null) ...[
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Clear due date',
                            onPressed: () {
                              setState(() {
                                _dueDate = null;
                                _hasTime = false;
                                _reminderMinutes = null;
                              });
                            },
                            icon: const Icon(Icons.clear),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _dueDate == null ? null : _pickDueTime,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 46),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: const Icon(
                              Icons.schedule_outlined,
                              size: 18,
                            ),
                            label: Text(
                              _dueDate != null && _hasTime
                                  ? formatDueTime(_dueDate!)
                                  : 'Add time',
                            ),
                          ),
                        ),
                        if (_dueDate != null && _hasTime) ...[
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Clear time',
                            onPressed: _clearDueTime,
                            icon: const Icon(Icons.clear),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Repeat',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: TaskRecurrence.values.map((r) {
                        return _QuickDatePill(
                          label: r.label,
                          isSelected: _recurrence == r,
                          onTap: () => setState(() => _recurrence = r),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _dueDate == null
                          ? 'Reminder (set a due date to enable)'
                          : 'Reminder',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: _dueDate == null
                            ? colorScheme.onSurfaceVariant
                            : null,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: _reminderOptions.map((opt) {
                        final selected =
                            _dueDate != null && _reminderMinutes == opt.$1;
                        return GlassPill(
                          isSelected: selected,
                          onTap: _dueDate == null
                              ? null
                              : () => setState(() => _reminderMinutes = opt.$1),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: Text(
                            opt.$2,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: _dueDate == null
                                  ? colorScheme.onSurfaceVariant.withValues(
                                      alpha: 0.5,
                                    )
                                  : (selected
                                        ? colorScheme.primary
                                        : colorScheme.onSurface),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Subtasks',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _subtaskController,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _addSubtask(),
                            decoration: const InputDecoration(
                              hintText: 'Add a checklist item...',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          tooltip: 'Add subtask',
                          onPressed: _addSubtask,
                          icon: const Icon(Icons.add_rounded),
                        ),
                      ],
                    ),
                    if (_subtasks.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ..._subtasks.map(
                        (s) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.subdirectory_arrow_right_rounded,
                            size: 18,
                          ),
                          title: Text(s.title),
                          trailing: IconButton(
                            tooltip: 'Remove subtask',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => setState(
                              () => _subtasks.removeWhere(
                                (item) => item.id == s.id,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    GlassButton(
                      label: _isEditing ? 'Save Changes' : 'Create Task',
                      icon: _isEditing
                          ? Icons.check_rounded
                          : Icons.add_rounded,
                      isLoading: _isSubmitting,
                      onPressed: _submit,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    );
  }
}

class _QuickDatePill extends StatelessWidget {
  const _QuickDatePill({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return GlassPill(
      isSelected: isSelected,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
          color: isSelected ? colorScheme.primary : colorScheme.onSurface,
        ),
      ),
    );
  }
}
