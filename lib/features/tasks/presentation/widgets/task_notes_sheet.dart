import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/liquid_glass.dart';
import '../../domain/entities/task_entity.dart';

/// Fast, focused bottom sheet for viewing, editing, or clearing a task's notes
/// (backed by the existing synced `tasks.description` column — zero schema
/// change required).
class TaskNotesSheet extends StatefulWidget {
  const TaskNotesSheet({
    super.key,
    required this.task,
    required this.onSave,
  });

  final TaskEntity task;
  final ValueChanged<String?> onSave;

  static Future<void> show(
    BuildContext context, {
    required TaskEntity task,
    required ValueChanged<String?> onSave,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TaskNotesSheet(task: task, onSave: onSave),
    );
  }

  @override
  State<TaskNotesSheet> createState() => _TaskNotesSheetState();
}

class _TaskNotesSheetState extends State<TaskNotesSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.task.description ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save(String? value) {
    final trimmed = value?.trim() ?? '';
    HapticFeedback.selectionClick();
    Navigator.of(context).pop();
    widget.onSave(trimmed.isEmpty ? null : trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final hasInitialNote = (widget.task.description?.trim().isNotEmpty ?? false);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          color: isDark ? const Color(0xFF141416) : const Color(0xFFFFFFFF),
          border: Border(
            top: BorderSide(
              color: isDark
                  ? const Color(0xFF26262A)
                  : const Color(0xFFE2DDD3),
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: cs.outlineVariant,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(
                      Icons.notes_rounded,
                      size: 18,
                      color: cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TASK NOTES',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.task.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close notes',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _controller,
                  autofocus: true,
                  minLines: 4,
                  maxLines: 10,
                  maxLength: 2000,
                  textInputAction: TextInputAction.newline,
                  decoration: const InputDecoration(
                    hintText: 'Write notes, links, or details for this task...',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 14),
                if (hasInitialNote) ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 50),
                            foregroundColor: cs.error,
                          ),
                          onPressed: () => _save(null),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Clear Notes'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: GlassButton(
                          label: 'Save Notes',
                          icon: Icons.check_rounded,
                          onPressed: () => _save(_controller.text),
                        ),
                      ),
                    ],
                  ),
                ] else
                  GlassButton(
                    label: 'Save Notes',
                    icon: Icons.check_rounded,
                    onPressed: () => _save(_controller.text),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
