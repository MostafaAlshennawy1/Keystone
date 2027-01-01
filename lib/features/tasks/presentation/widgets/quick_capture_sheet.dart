import 'package:flutter/material.dart';

import '../../domain/quick_capture_parser.dart';

/// Fast offline Quick Capture bottom sheet with live parsed-token chips
/// (supports mixed English & Arabic `!1 #study ~30m tomorrow 6pm`).
class QuickCaptureSheet extends StatefulWidget {
  const QuickCaptureSheet({super.key, required this.onSubmit});

  final ValueChanged<ParsedQuickCapture> onSubmit;

  static Future<void> show(
    BuildContext context, {
    required ValueChanged<ParsedQuickCapture> onSubmit,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => QuickCaptureSheet(onSubmit: onSubmit),
    );
  }

  @override
  State<QuickCaptureSheet> createState() => _QuickCaptureSheetState();
}

class _QuickCaptureSheetState extends State<QuickCaptureSheet> {
  final TextEditingController _controller = TextEditingController();
  ParsedQuickCapture _parsed = const ParsedQuickCapture(title: '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() {
      _parsed = QuickCaptureParser.parse(value);
    });
  }

  void _submit() {
    if (_parsed.title.trim().isEmpty) return;
    Navigator.of(context).pop();
    widget.onSubmit(_parsed);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final viewInsets = MediaQuery.viewInsetsOf(context);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Quick Capture',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onChanged: _onChanged,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                hintText: 'Read ch.4 tomorrow 6pm !1 #study ~45m',
              ),
            ),
            if (_parsed.matchedTokens.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final token in _parsed.matchedTokens)
                    Chip(
                      label: Text(token),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'Try: !1 !2 !3 · #work #study #personal · ~30m ~1h · today / اليوم · tomorrow / بكرة · 6pm',
              style: theme.textTheme.labelSmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _parsed.title.trim().isEmpty ? null : _submit,
              child: Text(
                _parsed.title.trim().isEmpty
                    ? 'Add Task'
                    : 'Add "${_parsed.title}"',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
