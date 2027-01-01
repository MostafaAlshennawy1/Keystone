import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/local_database.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/sound/keystone_sound_service.dart';
import '../../../../core/sound/keystone_sound_types.dart';
import '../../../../core/theme/liquid_glass.dart';
import '../../../settings/presentation/pages/settings_page.dart';
import '../../../unlocks/presentation/cubit/unlocks_cubit.dart';
import '../../../unlocks/presentation/cubit/unlocks_state.dart';
import '../../domain/entities/task_entity.dart';
import '../../domain/task_due_time.dart';
import '../cubit/tasks_cubit.dart';
import '../cubit/tasks_state.dart';
import 'subtask_editor_list.dart';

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
  static const List<(int?, String)> _reminderOptions = [
    (null, 'Off'),
    (0, 'At due time'),
    (15, '15m before'),
    (60, '1h before'),
    (1440, '1d before'),
  ];
  static const Set<int?> _presetReminderValues = {null, 0, 15, 60, 1440};
  static const String _customTagsKey = 'settings.custom_tags';
  static String _taskTagsKey(String taskId) => 'task.tags.$taskId';

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final GlobalKey<SubtaskEditorListState> _subtaskEditorKey =
      GlobalKey<SubtaskEditorListState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late TaskPriority _priority;
  late TaskCategory _category;
  late TaskRecurrence _recurrence;
  DateTime? _dueDate;
  bool _hasTime = false;
  int? _reminderMinutes;
  int? _estimatedMinutes;
  late List<SubTask> _subtasks;
  List<String> _availableTags = [];
  Set<String> _selectedTags = {};
  Set<String> _initialSelectedTags = {};
  bool _isDirty = false;
  bool _allowPop = false;
  bool _isConfirmingDiscard = false;
  bool _isSubmitting = false;
  String? _errorMessage;

  bool get _isEditing => widget.initialTask != null;
  bool get _hasCustomReminder =>
      _reminderMinutes != null &&
      !_presetReminderValues.contains(_reminderMinutes);
  bool get _isDueDateInPast {
    final due = _dueDate?.toLocal();
    if (due == null) return false;
    final now = DateTime.now();
    if (_hasTime) {
      return due.isBefore(now);
    }
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(due.year, due.month, due.day);
    return dueDay.isBefore(today);
  }
  LocalDatabase? get _localDb =>
      sl.isRegistered<LocalDatabase>() ? sl<LocalDatabase>() : null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialTask;
    _titleController = TextEditingController(text: initial?.title ?? '');
    _descriptionController = TextEditingController(
      text: initial?.description ?? '',
    );
    _titleController.addListener(_syncDirtyFlag);
    _descriptionController.addListener(_syncDirtyFlag);
    _priority = initial?.priority ?? TaskPriority.medium;
    _category = initial?.category ?? TaskCategory.general;
    _recurrence = initial?.recurrence ?? TaskRecurrence.none;
    _dueDate = initial?.dueDate?.toLocal();
    _hasTime = hasExplicitTime(_dueDate);
    _reminderMinutes = initial?.reminderMinutes;
    _estimatedMinutes = initial?.estimatedMinutes;
    _subtasks = List<SubTask>.from(initial?.subtasks ?? const []);
    _loadTags();
  }

  bool _subtasksEqual(List<SubTask> a, List<SubTask> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].title != b[i].title ||
          a[i].isCompleted != b[i].isCompleted ||
          a[i].note != b[i].note) {
        return false;
      }
    }
    return true;
  }

  bool _setsEqual(Set<String> a, Set<String> b) {
    return a.length == b.length && a.containsAll(b);
  }

  bool get _hasUnsavedChanges {
    final initial = widget.initialTask;
    final titleChanged =
        _titleController.text.trim() != (initial?.title ?? '').trim();
    final descChanged =
        _descriptionController.text.trim() !=
        (initial?.description ?? '').trim();
    final priorityChanged =
        _priority != (initial?.priority ?? TaskPriority.medium);
    final categoryChanged =
        _category != (initial?.category ?? TaskCategory.general);
    final recurrenceChanged =
        _recurrence != (initial?.recurrence ?? TaskRecurrence.none);
    final dueChanged =
        _dueDate?.millisecondsSinceEpoch !=
        initial?.dueDate?.toLocal().millisecondsSinceEpoch;
    final reminderChanged = _reminderMinutes != initial?.reminderMinutes;
    final subtasksChanged = !_subtasksEqual(
      _subtasks,
      initial?.subtasks ?? const [],
    );
    final tagsChanged = !_setsEqual(_selectedTags, _initialSelectedTags);
    final pendingSubtask =
        _subtaskEditorKey.currentState?.hasPendingText ?? false;
    return titleChanged ||
        descChanged ||
        priorityChanged ||
        categoryChanged ||
        recurrenceChanged ||
        dueChanged ||
        reminderChanged ||
        subtasksChanged ||
        tagsChanged ||
        pendingSubtask;
  }

  void _syncDirtyFlag() {
    final dirty = _hasUnsavedChanges;
    if (dirty != _isDirty && mounted) {
      setState(() => _isDirty = dirty);
    }
  }

  Future<bool> _confirmDiscard() async {
    if (_isConfirmingDiscard) return false;
    _isConfirmingDiscard = true;
    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) {
          final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
          return AlertDialog(
            backgroundColor: isDark
                ? const Color(0xFF141416)
                : const Color(0xFFFFFFFF),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(
                color: isDark
                    ? const Color(0xFF26262A)
                    : const Color(0xFFE2DDD3),
              ),
            ),
            title: const Text('Discard changes?'),
            content: const Text(
              'You have unsaved changes. Are you sure you want to close?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(false),
                child: const Text('Keep editing'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogCtx).pop(true),
                child: const Text('Discard'),
              ),
            ],
          );
        },
      );
      return result ?? false;
    } finally {
      _isConfirmingDiscard = false;
    }
  }

  Future<void> _handleClose() async {
    if (_isSubmitting) return;
    if (!_hasUnsavedChanges) {
      _allowPop = true;
      Navigator.of(context).pop();
      return;
    }
    final discard = await _confirmDiscard();
    if (discard && mounted) {
      _allowPop = true;
      Navigator.of(context).pop();
    }
  }

  Future<void> _loadTags() async {
    final db = _localDb;
    if (db == null) return;
    try {
      final rawTags = await db.getSetting(_customTagsKey);
      final loadedTags = _decodeStringList(rawTags);
      final initial = widget.initialTask;
      final selected = initial != null
          ? _decodeStringList(await db.getSetting(_taskTagsKey(initial.id)))
          : const <String>[];
      for (final tag in selected) {
        if (!loadedTags.any((t) => t.toLowerCase() == tag.toLowerCase())) {
          loadedTags.add(tag);
        }
      }
      if (!mounted) return;
      setState(() {
        _availableTags = loadedTags;
        _selectedTags = selected.toSet();
        _initialSelectedTags = selected.toSet();
      });
    } catch (_) {
      // Keep in-memory tags if local DB is unavailable (e.g., widget tests).
    }
  }

  List<String> _decodeStringList(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<String>()
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<void> _persistAvailableTags() async {
    final db = _localDb;
    if (db == null) return;
    try {
      await db.setSetting(_customTagsKey, jsonEncode(_availableTags));
    } catch (_) {}
  }

  Future<void> _persistTaskTags(String taskId) async {
    final db = _localDb;
    if (db == null) return;
    try {
      await db.setSetting(
        _taskTagsKey(taskId),
        jsonEncode(_selectedTags.toList()),
      );
    } catch (_) {}
  }

  Future<void> _showCustomReminderDialog() async {
    final dueLocal = _dueDate?.toLocal();
    if (dueLocal == null) return;

    final result = await showDialog<int>(
      context: context,
      builder: (_) => _CustomReminderDialog(
        dueLocal: dueLocal,
        hasTime: _hasTime,
        initialMinutes: _hasCustomReminder ? _reminderMinutes : null,
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _reminderMinutes = result;
      });
    }
  }

  Future<void> _showAddTagDialog() async {
    final added = await showDialog<String>(
      context: context,
      builder: (_) => const _AddTagDialog(),
    );

    if (added == null || added.isEmpty || !mounted) return;
    setState(() {
      final existing = _availableTags.cast<String?>().firstWhere(
        (t) => t?.toLowerCase() == added.toLowerCase(),
        orElse: () => null,
      );
      if (existing != null) {
        _selectedTags.add(existing);
      } else {
        _availableTags.add(added);
        _selectedTags.add(added);
      }
    });
    await _persistAvailableTags();
  }

  Future<void> _removeTag(String tag) async {
    setState(() {
      _availableTags.remove(tag);
      _selectedTags.remove(tag);
    });
    await _persistAvailableTags();
  }

  @override
  void dispose() {
    _titleController.removeListener(_syncDirtyFlag);
    _descriptionController.removeListener(_syncDirtyFlag);
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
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

    final committedSubtasks =
        _subtaskEditorKey.currentState?.commitPendingAdd() ?? _subtasks;
    _subtasks = committedSubtasks;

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
      final beforeIds = initial == null && cubit.state is TasksLoaded
          ? (cubit.state as TasksLoaded).allTasks.map((t) => t.id).toSet()
          : const <String>{};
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
          estimatedMinutes: _estimatedMinutes,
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
            estimatedMinutes: _estimatedMinutes,
            clearEstimatedMinutes: _estimatedMinutes == null,
          ),
        );
      }

      if (!mounted) return;
      if (success) {
        if (initial != null) {
          await _persistTaskTags(initial.id);
        } else if (_selectedTags.isNotEmpty && cubit.state is TasksLoaded) {
          // Item 42: persist tags on newly created tasks too (not only edits).
          final createdTasks = (cubit.state as TasksLoaded).allTasks
              .where((t) => !beforeIds.contains(t.id) && t.title == title)
              .toList();
          if (createdTasks.isNotEmpty) {
            await _persistTaskTags(createdTasks.last.id);
          }
        }
        if (!mounted) return;
        _allowPop = true;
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

    return PopScope(
      canPop: _allowPop || (!_isDirty && !_hasUnsavedChanges),
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await _confirmDiscard();
        if (discard && context.mounted) {
          _allowPop = true;
          Navigator.of(context).pop();
        }
      },
      child: ClipRRect(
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
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _isEditing ? 'Edit Task' : 'New Task',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: _handleClose,
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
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
                      maxLength: 200,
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
                      maxLength: 2000,
                      minLines: 2,
                      maxLines: 4,
                      textInputAction: TextInputAction.newline,
                      decoration: const InputDecoration(
                        labelText: 'Notes (optional)',
                        hintText: 'Add notes, links, or details...',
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
                    const SizedBox(height: 12),
                    Text(
                      'Tags',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ..._availableTags.map((tag) {
                          final selected = _selectedTags.contains(tag);
                          return GlassPill(
                            isSelected: selected,
                            onTap: () {
                              setState(() {
                                if (selected) {
                                  _selectedTags.remove(tag);
                                } else {
                                  _selectedTags.add(tag);
                                }
                              });
                            },
                            padding: const EdgeInsets.only(
                              left: 12,
                              right: 6,
                              top: 6,
                              bottom: 6,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  tag,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: selected
                                        ? colorScheme.primary
                                        : colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                GestureDetector(
                                  onTap: () => _removeTag(tag),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 14,
                                    color: selected
                                        ? colorScheme.primary
                                        : colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        GlassPill(
                          isSelected: false,
                          onTap: _showAddTagDialog,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Text(
                            '+ Tag',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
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
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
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
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            onPressed: _clearDueTime,
                            icon: const Icon(Icons.clear),
                          ),
                        ],
                      ],
                    ),
                    if (_isDueDateInPast) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 15,
                            color: isDark
                                ? const Color(0xFFE5A93C)
                                : const Color(0xFFB45309),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'This due date is in the past.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: isDark
                                    ? const Color(0xFFE5A93C)
                                    : const Color(0xFFB45309),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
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
                      'Estimated focus time',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final mins in const [15, 25, 50, 90])
                          _QuickDatePill(
                            label: '${mins}m',
                            isSelected: _estimatedMinutes == mins,
                            onTap: () => setState(
                              () => _estimatedMinutes =
                                  _estimatedMinutes == mins ? null : mins,
                            ),
                          ),
                      ],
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
                      children: [
                        ..._reminderOptions.map((opt) {
                          final selected =
                              _dueDate != null && _reminderMinutes == opt.$1;
                          return GlassPill(
                            isSelected: selected,
                            onTap: _dueDate == null
                                ? null
                                : () =>
                                      setState(() => _reminderMinutes = opt.$1),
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
                        }),
                        GlassPill(
                          isSelected: _dueDate != null && _hasCustomReminder,
                          onTap: _dueDate == null
                              ? null
                              : _showCustomReminderDialog,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: Text(
                            _dueDate != null && _hasCustomReminder
                                ? '${_reminderMinutes}m before'
                                : 'Custom',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: _dueDate != null && _hasCustomReminder
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: _dueDate == null
                                  ? colorScheme.onSurfaceVariant.withValues(
                                      alpha: 0.5,
                                    )
                                  : (_hasCustomReminder
                                        ? colorScheme.primary
                                        : colorScheme.onSurface),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (sl.isRegistered<KeystoneSoundService>()) ...[
                      _AlarmSoundRow(
                        enabled: _dueDate != null && _reminderMinutes != null,
                      ),
                      const SizedBox(height: 16),
                    ],
                    SubtaskEditorList(
                      key: _subtaskEditorKey,
                      subtasks: _subtasks,
                      headerLabel: 'Subtasks',
                      onChanged: (updated) {
                        setState(() => _subtasks = updated);
                      },
                    ),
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

class _AlarmSoundRow extends StatefulWidget {
  const _AlarmSoundRow({required this.enabled});

  final bool enabled;

  @override
  State<_AlarmSoundRow> createState() => _AlarmSoundRowState();
}

class _AlarmSoundRowState extends State<_AlarmSoundRow> {
  KeystoneSoundService get _sound => sl<KeystoneSoundService>();

  @override
  void initState() {
    super.initState();
    _sound.init().then((_) {
      if (mounted) setState(() {});
    });
  }

  Set<String> _unlockedIds(BuildContext context) {
    try {
      final state = context.read<UnlocksCubit>().state;
      if (state is UnlocksLoaded) return state.activeUnlockIds;
    } catch (_) {}
    if (sl.isRegistered<UnlocksCubit>()) {
      final state = sl<UnlocksCubit>().state;
      if (state is UnlocksLoaded) return state.activeUnlockIds;
    }
    return const <String>{};
  }

  Future<void> _openPicker() async {
    final unlocked = _unlockedIds(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        final cs = theme.colorScheme;
        final hairline = theme.dividerColor;
        return StatefulBuilder(
          builder: (ctx, setSheetState) => SafeArea(
            top: false,
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: hairline),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Alarm Sound (app-wide)',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final pack in KeystoneSoundPack.values)
                        Builder(
                          builder: (_) {
                            final gate = SettingsPage.unlockIdForSoundPack(pack);
                            final isLocked =
                                gate != null && !unlocked.contains(gate);
                            return ChoiceChip(
                              avatar: isLocked
                                  ? Icon(
                                      Icons.lock_outline_rounded,
                                      size: 14,
                                      color: cs.onSurfaceVariant,
                                    )
                                  : null,
                              label: Text(pack.displayName),
                              selected: _sound.pack == pack && !isLocked,
                              onSelected: (_) async {
                                if (isLocked) {
                                  Navigator.of(sheetCtx).pop();
                                  ScaffoldMessenger.of(context)
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          '${pack.displayName} is locked. Unlock it in Unlocks.',
                                        ),
                                      ),
                                    );
                                  return;
                                }
                                await _sound.setPack(pack);
                                if (pack != KeystoneSoundPack.silent) {
                                  await _sound.playCue(
                                    KeystoneCue.reminderChime,
                                  );
                                }
                                if (!mounted) return;
                                setState(() {});
                                setSheetState(() {});
                              },
                              showCheckmark: false,
                            );
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Row(
      children: [
        Expanded(
          child: GlassPill(
            onTap: _openPicker,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(
                  Icons.notifications_active_outlined,
                  size: 16,
                  color: widget.enabled ? cs.primary : cs.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Alarm sound (app-wide) · ${_sound.pack.displayName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: widget.enabled
                          ? cs.onSurface
                          : cs.onSurfaceVariant,
                    ),
                  ),
                ),
                Icon(
                  Icons.expand_more_rounded,
                  size: 18,
                  color: cs.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        GlassPill(
          onTap: () => _sound.playCue(KeystoneCue.reminderChime),
          padding: const EdgeInsets.all(10),
          child: Icon(
            Icons.volume_up_outlined,
            size: 18,
            color: cs.onSurface,
          ),
        ),
      ],
    );
  }
}

class _CustomReminderDialog extends StatefulWidget {
  const _CustomReminderDialog({
    required this.dueLocal,
    required this.hasTime,
    this.initialMinutes,
  });

  final DateTime dueLocal;
  final bool hasTime;
  final int? initialMinutes;

  @override
  State<_CustomReminderDialog> createState() => _CustomReminderDialogState();
}

class _CustomReminderDialogState extends State<_CustomReminderDialog> {
  late final TextEditingController _controller;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialMinutes != null ? '${widget.initialMinutes}' : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submitMinutes() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null || parsed < 1 || parsed > 10080) {
      setState(() {
        _validationError = 'Enter a number between 1 and 10080.';
      });
      return;
    }
    Navigator.of(context).pop(parsed);
  }

  Future<void> _pickClockTime() async {
    final initialTime = widget.hasTime
        ? TimeOfDay(hour: widget.dueLocal.hour, minute: widget.dueLocal.minute)
        : TimeOfDay.fromDateTime(DateTime.now());
    final picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );
    if (picked == null || !mounted) return;
    final pickedDateTime = DateTime(
      widget.dueLocal.year,
      widget.dueLocal.month,
      widget.dueLocal.day,
      picked.hour,
      picked.minute,
    );
    final diffMinutes = widget.dueLocal.difference(pickedDateTime).inMinutes;
    final clamped = diffMinutes < 0 ? 0 : diffMinutes;
    Navigator.of(context).pop(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return AlertDialog(
      backgroundColor: isDark
          ? const Color(0xFF141416)
          : const Color(0xFFFFFFFF),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isDark ? const Color(0xFF26262A) : const Color(0xFFE2DDD3),
        ),
      ),
      title: const Text('Custom reminder'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submitMinutes(),
            decoration: InputDecoration(
              labelText: 'Minutes before due time',
              hintText: 'e.g. 45 (1–10080)',
              errorText: _validationError,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _pickClockTime,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.schedule_outlined, size: 18),
            label: Text(
              'Pick clock time',
              style: theme.textTheme.labelLarge?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submitMinutes, child: const Text('Set')),
      ],
    );
  }
}

class _AddTagDialog extends StatefulWidget {
  const _AddTagDialog();

  @override
  State<_AddTagDialog> createState() => _AddTagDialogState();
}

class _AddTagDialogState extends State<_AddTagDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final tag = _controller.text.trim();
    if (tag.isEmpty) return;
    Navigator.of(context).pop(tag);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AlertDialog(
      backgroundColor: isDark
          ? const Color(0xFF141416)
          : const Color(0xFFFFFFFF),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isDark ? const Color(0xFF26262A) : const Color(0xFFE2DDD3),
        ),
      ),
      title: const Text('Add tag'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: const InputDecoration(
          labelText: 'Tag name',
          hintText: 'e.g. Deep Work',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Add')),
      ],
    );
  }
}
