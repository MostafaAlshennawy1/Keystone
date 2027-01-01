import 'package:flutter/material.dart';

import '../../data/habit_repository.dart';
import '../../domain/habit_entities.dart';

/// Compact, collapsible daily habits strip kept visually and logically
/// separate from one-off tasks, points, and `daily_stats`.
class HabitsStrip extends StatelessWidget {
  const HabitsStrip({
    super.key,
    required this.habits,
    required this.completedIds,
    required this.onToggle,
    required this.onManage,
  });

  final List<HabitEntity> habits;
  final Set<String> completedIds;
  final ValueChanged<String> onToggle;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final doneCount = habits.where((h) => completedIds.contains(h.id)).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'HABITS',
              style: theme.textTheme.labelMedium?.copyWith(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.4,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$doneCount / ${habits.length}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: cs.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: onManage,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 40),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              child: const Text('Manage'),
            ),
          ],
        ),
        if (habits.isEmpty)
          InkWell(
            onTap: onManage,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Text(
                'Add a daily habit or routine (separate from tasks & rating)',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          SizedBox(
            height: 56,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: habits.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final habit = habits[index];
                final done = completedIds.contains(habit.id);
                return InkWell(
                  onTap: () => onToggle(habit.id),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: done ? cs.primary : cs.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: done ? cs.primary : cs.outlineVariant,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          done
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 18,
                          color: done ? cs.onPrimary : cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          habit.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: done ? cs.onPrimary : cs.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Modal sheet to add and remove recurring habits without leaving Home.
Future<void> showManageHabitsSheet(
  BuildContext context, {
  required HabitRepository repository,
  required VoidCallback onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetCtx) => _ManageHabitsSheetBody(
      repository: repository,
      onChanged: onChanged,
    ),
  );
}

class _ManageHabitsSheetBody extends StatefulWidget {
  const _ManageHabitsSheetBody({
    required this.repository,
    required this.onChanged,
  });

  final HabitRepository repository;
  final VoidCallback onChanged;

  @override
  State<_ManageHabitsSheetBody> createState() => _ManageHabitsSheetBodyState();
}

class _ManageHabitsSheetBodyState extends State<_ManageHabitsSheetBody> {
  final TextEditingController _controller = TextEditingController();
  List<HabitEntity> _habits = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final list = await widget.repository.getActiveHabits();
    if (!mounted) return;
    setState(() {
      _habits = list;
      _loading = false;
    });
  }

  Future<void> _add() async {
    final title = _controller.text.trim();
    if (title.isEmpty) return;
    _controller.clear();
    await widget.repository.createHabit(title);
    widget.onChanged();
    await _reload();
  }

  Future<void> _delete(String id) async {
    await widget.repository.deleteHabit(id);
    widget.onChanged();
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.viewInsetsOf(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Manage Habits',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _add(),
                    decoration: const InputDecoration(
                      hintText: 'e.g., Read 20 minutes',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _add, child: const Text('Add')),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (_habits.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No habits yet. Add one above.'),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _habits.length,
                  itemBuilder: (_, i) {
                    final h = _habits[i];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(h.title),
                      trailing: IconButton(
                        tooltip: 'Delete habit',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () => _delete(h.id),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
