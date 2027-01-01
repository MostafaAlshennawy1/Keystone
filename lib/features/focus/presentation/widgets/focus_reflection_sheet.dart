import 'package:flutter/material.dart';

import '../../domain/entities/focus_session.dart';

/// Optional non-blocking post-block reflection sheet (`Deep` / `Steady` /
/// `Distracted` + 1-line note). Rule 2 safe: only shown *after* the session
/// leaves `'running'` and is already persisted.
class FocusReflectionSheet extends StatefulWidget {
  const FocusReflectionSheet({
    super.key,
    required this.actualMinutes,
    required this.onSave,
  });

  final int actualMinutes;
  final void Function(String? quality, String? note) onSave;

  static Future<void> show(
    BuildContext context, {
    required int actualMinutes,
    required void Function(String? quality, String? note) onSave,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => FocusReflectionSheet(
        actualMinutes: actualMinutes,
        onSave: onSave,
      ),
    );
  }

  @override
  State<FocusReflectionSheet> createState() => _FocusReflectionSheetState();
}

class _FocusReflectionSheetState extends State<FocusReflectionSheet> {
  String? _quality;
  final TextEditingController _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final options = const [
      (FocusSession.qualityDeep, 'Deep'),
      (FocusSession.qualitySteady, 'Steady'),
      (FocusSession.qualityDistracted, 'Distracted'),
    ];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Block saved · ${widget.actualMinutes}m',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Optional quick reflection (skip anytime):',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (value, label) in options)
                  ChoiceChip(
                    label: Text(label),
                    selected: _quality == value,
                    onSelected: (sel) =>
                        setState(() => _quality = sel ? value : null),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              maxLength: 200,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'One-line takeaway or distraction note...',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    child: const Text('Skip'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      final note = _noteController.text.trim();
                      Navigator.of(context).pop();
                      widget.onSave(_quality, note.isEmpty ? null : note);
                    },
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
