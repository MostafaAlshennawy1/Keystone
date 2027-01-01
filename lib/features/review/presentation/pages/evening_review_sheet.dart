import 'package:flutter/material.dart';

import '../../../tasks/domain/entities/task_entity.dart';

/// 3-step Evening Wrap-Up flow (`T1.3`):
///   1. Stragglers due today (Mark done / Move to tomorrow)
///   2. Tomorrow's Big 3 pickers
///   3. Today's Summary (points, focus minutes, streak)
class EveningReviewSheet extends StatefulWidget {
  const EveningReviewSheet({
    super.key,
    required this.stragglers,
    required this.openTasks,
    required this.todayFocusMinutes,
    required this.currentStreak,
    required this.todayPoints,
    required this.onMarkDone,
    required this.onMoveToTomorrow,
    required this.onPickTomorrowBig3,
  });

  final List<TaskEntity> stragglers;
  final List<TaskEntity> openTasks;
  final int todayFocusMinutes;
  final int currentStreak;
  final int todayPoints;
  final ValueChanged<String> onMarkDone;
  final ValueChanged<String> onMoveToTomorrow;
  final ValueChanged<List<TaskEntity>> onPickTomorrowBig3;

  static Future<void> show(
    BuildContext context, {
    required List<TaskEntity> stragglers,
    required List<TaskEntity> openTasks,
    required int todayFocusMinutes,
    required int currentStreak,
    required int todayPoints,
    required ValueChanged<String> onMarkDone,
    required ValueChanged<String> onMoveToTomorrow,
    required ValueChanged<List<TaskEntity>> onPickTomorrowBig3,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => EveningReviewSheet(
        stragglers: stragglers,
        openTasks: openTasks,
        todayFocusMinutes: todayFocusMinutes,
        currentStreak: currentStreak,
        todayPoints: todayPoints,
        onMarkDone: onMarkDone,
        onMoveToTomorrow: onMoveToTomorrow,
        onPickTomorrowBig3: onPickTomorrowBig3,
      ),
    );
  }

  @override
  State<EveningReviewSheet> createState() => _EveningReviewSheetState();
}

class _EveningReviewSheetState extends State<EveningReviewSheet> {
  late int _step;
  final Set<String> _handledIds = {};
  final Set<String> _pickedBig3 = {};

  @override
  void initState() {
    super.initState();
    _step = widget.stragglers.isEmpty ? 1 : 0;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final remaining = widget.stragglers
        .where((t) => !_handledIds.contains(t.id))
        .toList();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'EVENING WRAP-UP · ${_step + 1}/3',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Close review',
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_step == 0) ...[
              Text(
                remaining.isEmpty
                    ? 'All caught up on today\'s tasks.'
                    : 'Wrap up today\'s stragglers',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final t in remaining)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Wrap(
                          spacing: 4,
                          children: [
                            IconButton(
                              tooltip: 'Move to tomorrow',
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              icon: const Icon(Icons.schedule_send_rounded),
                              onPressed: () {
                                widget.onMoveToTomorrow(t.id);
                                setState(() => _handledIds.add(t.id));
                              },
                            ),
                            IconButton(
                              tooltip: 'Mark done',
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              icon: const Icon(Icons.check_circle_outline),
                              onPressed: () {
                                widget.onMarkDone(t.id);
                                setState(() => _handledIds.add(t.id));
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => setState(() => _step = 1),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                child: const Text('Next: Tomorrow\'s Big 3'),
              ),
            ] else if (_step == 1) ...[
              Text(
                'Pick tomorrow\'s Big 3 (${_pickedBig3.length}/3)',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final t in widget.openTasks.take(15))
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _pickedBig3.contains(t.id),
                        title: Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onChanged: (checked) {
                          setState(() {
                            if (checked == true && _pickedBig3.length < 3) {
                              _pickedBig3.add(t.id);
                            } else {
                              _pickedBig3.remove(t.id);
                            }
                          });
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () {
                  final selected = widget.openTasks
                      .where((t) => _pickedBig3.contains(t.id))
                      .toList();
                  if (selected.isNotEmpty) {
                    widget.onPickTomorrowBig3(selected);
                  }
                  setState(() => _step = 2);
                },
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                child: const Text('Finish Review'),
              ),
            ] else ...[
              Text(
                'Today\'s Summary',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _StatTile(
                    label: 'Focus',
                    value: '${widget.todayFocusMinutes}m',
                  ),
                  const SizedBox(width: 8),
                  _StatTile(
                    label: 'Points',
                    value: '+${widget.todayPoints}',
                  ),
                  const SizedBox(width: 8),
                  _StatTile(
                    label: 'Streak',
                    value: '${widget.currentStreak}d',
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                child: const Text('Goodnight'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
