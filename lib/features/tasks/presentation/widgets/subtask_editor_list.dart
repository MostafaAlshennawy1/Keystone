import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/task_entity.dart';

/// Monochrome inline-editable, reorderable checklist widget for task subtasks.
class SubtaskEditorList extends StatefulWidget {
  const SubtaskEditorList({
    super.key,
    required this.subtasks,
    required this.onChanged,
    this.onPromote,
    this.onDeleted,
    this.onToggle,
    this.headerLabel = 'Checklist',
  });

  final List<SubTask> subtasks;
  final ValueChanged<List<SubTask>> onChanged;
  final ValueChanged<SubTask>? onPromote;
  final void Function(SubTask sub, int index)? onDeleted;
  final ValueChanged<SubTask>? onToggle;
  final String headerLabel;

  @override
  State<SubtaskEditorList> createState() => SubtaskEditorListState();
}

class SubtaskEditorListState extends State<SubtaskEditorList> {
  static const Uuid _uuid = Uuid();

  String? _editingId;
  TextEditingController? _editController;
  FocusNode? _editFocusNode;
  final TextEditingController _addController = TextEditingController();
  bool _isAdding = false;
  final FocusNode _addFocusNode = FocusNode();

  /// Whether the "Add subtask" input has uncommitted non-whitespace text.
  bool get hasPendingText => _isAdding && _addController.text.trim().isNotEmpty;

  /// Commits any uncommitted text in the "Add subtask" field and returns the
  /// updated subtask list (or [widget.subtasks] if nothing was pending).
  List<SubTask> commitPendingAdd() {
    if (!_isAdding) return widget.subtasks;
    final text = _addController.text.trim();
    if (text.isEmpty) {
      setState(() => _isAdding = false);
      return widget.subtasks;
    }
    final added = SubTask(id: _uuid.v4(), title: text);
    final next = [...widget.subtasks, added];
    _addController.clear();
    setState(() => _isAdding = false);
    widget.onChanged(next);
    return next;
  }

  @override
  void dispose() {
    _editController?.dispose();
    _editFocusNode?.dispose();
    _addController.dispose();
    _addFocusNode.dispose();
    super.dispose();
  }

  void _startEditing(SubTask sub) {
    _editController?.dispose();
    _editFocusNode?.dispose();
    final controller = TextEditingController(text: sub.title);
    final focusNode = FocusNode();
    setState(() {
      _editingId = sub.id;
      _editController = controller;
      _editFocusNode = focusNode;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editingId == sub.id) {
        focusNode.requestFocus();
        controller.selection = TextSelection.collapsed(
          offset: controller.text.length,
        );
      }
    });
  }

  void _commitEdit(SubTask sub) {
    final trimmed = _editController?.text.trim() ?? '';
    _cancelEdit();
    if (trimmed.isEmpty || trimmed == sub.title) return;
    final next = widget.subtasks
        .map((s) => s.id == sub.id ? s.copyWith(title: trimmed) : s)
        .toList();
    widget.onChanged(next);
  }

  void _cancelEdit() {
    final oldController = _editController;
    final oldFocus = _editFocusNode;
    setState(() {
      _editingId = null;
      _editController = null;
      _editFocusNode = null;
    });
    oldController?.dispose();
    oldFocus?.dispose();
  }

  void _commitAdd() {
    final text = _addController.text.trim();
    if (text.isEmpty) {
      setState(() => _isAdding = false);
      return;
    }
    final added = SubTask(id: _uuid.v4(), title: text);
    _addController.clear();
    widget.onChanged([...widget.subtasks, added]);
    // Keep the input focused for rapid multi-entry.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isAdding) {
        _addFocusNode.requestFocus();
      }
    });
  }

  void _handleReorder(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex--;
    if (oldIndex == newIndex) return;
    final next = List<SubTask>.of(widget.subtasks);
    final item = next.removeAt(oldIndex);
    next.insert(newIndex, item);
    widget.onChanged(next);
  }

  void _handleToggle(SubTask sub) {
    final customToggle = widget.onToggle;
    if (customToggle != null) {
      customToggle(sub);
      return;
    }
    final next = widget.subtasks
        .map(
          (s) => s.id == sub.id ? s.copyWith(isCompleted: !s.isCompleted) : s,
        )
        .toList();
    widget.onChanged(next);
  }

  void _handleDelete(SubTask sub, int index) {
    if (_editingId == sub.id) {
      _cancelEdit();
    }
    final next = List<SubTask>.of(widget.subtasks)..removeAt(index);
    widget.onChanged(next);
    widget.onDeleted?.call(sub, index);
  }

  Future<void> _editSubtaskNote(SubTask sub) async {
    final controller = TextEditingController(text: sub.note ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (dc) => AlertDialog(
        title: Text(
          sub.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 5,
          maxLength: 2000,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(
            hintText: 'Add a note for this subtask...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          if (sub.hasNote)
            TextButton(
              onPressed: () => Navigator.of(dc).pop(''),
              child: const Text('Clear'),
            ),
          TextButton(
            onPressed: () => Navigator.of(dc).pop(null),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dc).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || !mounted) return;
    final next = widget.subtasks
        .map(
          (s) => s.id == sub.id
              ? (result.isEmpty
                    ? s.copyWith(clearNote: true)
                    : s.copyWith(note: result))
              : s,
        )
        .toList();
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total = widget.subtasks.length;
    final completed = widget.subtasks.where((s) => s.isCompleted).length;
    final progress = total == 0 ? 0.0 : completed / total;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(
              widget.headerLabel,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            if (total > 0)
              Text(
                '$completed / $total',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
        if (total > 0) ...[
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 2,
              color: scheme.outlineVariant.withValues(alpha: 0.45),
              alignment: Alignment.centerLeft,
              child: AnimatedFractionallySizedBox(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                widthFactor: progress.clamp(0.0, 1.0),
                child: Container(height: 2, color: scheme.onSurface),
              ),
            ),
          ),
        ],
        const SizedBox(height: 6),
        if (widget.subtasks.isNotEmpty)
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: widget.subtasks.length,
            onReorder: _handleReorder,
            proxyDecorator: (child, index, animation) {
              return Material(
                color: scheme.surfaceContainerHighest,
                elevation: 2,
                borderRadius: BorderRadius.circular(10),
                child: child,
              );
            },
            itemBuilder: (context, index) {
              final sub = widget.subtasks[index];
              final isEditing = _editingId == sub.id;

              return Padding(
                key: ValueKey('subtask_${sub.id}'),
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    ReorderableDragStartListener(
                      index: index,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 8,
                        ),
                        child: Icon(
                          Icons.drag_indicator_rounded,
                          size: 18,
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: Checkbox(
                        value: sub.isCompleted,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        activeColor: scheme.onSurface,
                        checkColor: scheme.surface,
                        side: BorderSide(
                          color: scheme.outline,
                          width: 1.4,
                        ),
                        onChanged: (_) => _handleToggle(sub),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: isEditing
                          ? TextField(
                              controller: _editController,
                              focusNode: _editFocusNode,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _commitEdit(sub),
                              onTapOutside: (_) => _commitEdit(sub),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurface,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: BorderSide(color: scheme.outline),
                                ),
                              ),
                            )
                          : InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => _startEditing(sub),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 6,
                                ),
                                child: Text(
                                  sub.title,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    decoration: sub.isCompleted
                                        ? TextDecoration.lineThrough
                                        : null,
                                    color: sub.isCompleted
                                        ? scheme.onSurfaceVariant
                                        : scheme.onSurface,
                                  ),
                                ),
                              ),
                            ),
                    ),
                    IconButton(
                      tooltip: sub.hasNote ? 'Edit subtask note' : 'Add subtask note',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      padding: EdgeInsets.zero,
                      iconSize: 17,
                      color: sub.hasNote
                          ? scheme.onSurface
                          : scheme.onSurfaceVariant.withValues(alpha: 0.7),
                      icon: Icon(
                        sub.hasNote
                            ? Icons.sticky_note_2_rounded
                            : Icons.sticky_note_2_outlined,
                      ),
                      onPressed: () => _editSubtaskNote(sub),
                    ),
                    if (widget.onPromote != null)
                      IconButton(
                        tooltip: 'Promote to task',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        color: scheme.onSurfaceVariant,
                        icon: const Icon(Icons.open_in_new_rounded),
                        onPressed: () => widget.onPromote!(sub),
                      ),
                    IconButton(
                      tooltip: 'Delete subtask',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      color: scheme.onSurfaceVariant,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => _handleDelete(sub, index),
                    ),
                  ],
                ),
              );
            },
          ),
        if (_isAdding)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                const SizedBox(width: 26),
                Expanded(
                  child: TextField(
                    controller: _addController,
                    focusNode: _addFocusNode,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _commitAdd(),
                    decoration: InputDecoration(
                      hintText: 'Add a checklist item...',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(color: scheme.outlineVariant),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Confirm subtask',
                  visualDensity: VisualDensity.compact,
                  iconSize: 20,
                  color: scheme.onSurface,
                  icon: const Icon(Icons.check_rounded),
                  onPressed: _commitAdd,
                ),
                IconButton(
                  tooltip: 'Cancel',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  color: scheme.onSurfaceVariant,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () {
                    _addController.clear();
                    setState(() => _isAdding = false);
                  },
                ),
              ],
            ),
          )
        else
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: scheme.onSurfaceVariant,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add subtask'),
              onPressed: () {
                setState(() => _isAdding = true);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _addFocusNode.requestFocus();
                });
              },
            ),
          ),
      ],
    );
  }
}
