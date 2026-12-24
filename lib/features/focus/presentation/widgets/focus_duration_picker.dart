import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/entities/focus_theme_spec.dart';

/// Compact flat duration picker for choosing a focus block length (5..180 min).
class FocusDurationPicker extends StatelessWidget {
  const FocusDurationPicker({
    super.key,
    required this.selectedMinutes,
    required this.onChanged,
    required this.theme,
    this.enabled = true,
  });

  static const List<int> presets = <int>[25, 50, 90];
  static const int minMinutes = 5;
  static const int maxMinutes = 180;

  final int selectedMinutes;
  final ValueChanged<int> onChanged;
  final FocusThemeSpec theme;
  final bool enabled;

  bool get _isCustomSelected => !presets.contains(selectedMinutes);

  Future<void> _openCustomDialog(BuildContext context) async {
    final picked = await showDialog<int>(
      context: context,
      builder: (_) => _CustomDurationDialog(
        initialMinutes: selectedMinutes,
        minMinutes: minMinutes,
        maxMinutes: maxMinutes,
        theme: theme,
      ),
    );
    if (picked != null) {
      onChanged(picked.clamp(minMinutes, maxMinutes));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        for (final minutes in presets)
          _DurationPill(
            label: '${minutes}m',
            isSelected: selectedMinutes == minutes,
            theme: theme,
            onTap: enabled ? () => onChanged(minutes) : null,
          ),
        _DurationPill(
          label: _isCustomSelected ? 'Custom · ${selectedMinutes}m' : 'Custom',
          isSelected: _isCustomSelected,
          theme: theme,
          onTap: enabled ? () => _openCustomDialog(context) : null,
        ),
      ],
    );
  }
}

class _CustomDurationDialog extends StatefulWidget {
  const _CustomDurationDialog({
    required this.initialMinutes,
    required this.minMinutes,
    required this.maxMinutes,
    required this.theme,
  });

  final int initialMinutes;
  final int minMinutes;
  final int maxMinutes;
  final FocusThemeSpec theme;

  @override
  State<_CustomDurationDialog> createState() => _CustomDurationDialogState();
}

class _CustomDurationDialogState extends State<_CustomDurationDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialMinutes.toString());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = int.tryParse(_controller.text.trim());
    if (value == null) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pop(value.clamp(widget.minMinutes, widget.maxMinutes));
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    return AlertDialog(
      backgroundColor: theme.backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(8)),
        side: BorderSide(
          color: theme.mutedColor.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      title: Text(
        'Custom block length',
        style: TextStyle(
          color: theme.digitColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: TextStyle(
          color: theme.digitColor,
          fontSize: 18,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        decoration: InputDecoration(
          hintText: '${widget.minMinutes}–${widget.maxMinutes}',
          hintStyle: TextStyle(
            color: theme.mutedColor.withValues(alpha: 0.6),
          ),
          suffixText: 'min',
          suffixStyle: TextStyle(color: theme.mutedColor),
          enabledBorder: UnderlineInputBorder(
            borderSide: BorderSide(
              color: theme.mutedColor.withValues(alpha: 0.4),
            ),
          ),
          focusedBorder: UnderlineInputBorder(
            borderSide: BorderSide(color: theme.accentColor, width: 1.5),
          ),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: theme.mutedColor),
          child: const Text('CANCEL'),
        ),
        TextButton(
          onPressed: _submit,
          style: TextButton.styleFrom(
            backgroundColor: theme.accentColor,
            foregroundColor: theme.backgroundColor,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(4)),
            ),
          ),
          child: const Text('SET'),
        ),
      ],
    );
  }
}

class _DurationPill extends StatelessWidget {
  const _DurationPill({
    required this.label,
    required this.isSelected,
    required this.theme,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final FocusThemeSpec theme;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = isSelected
        ? theme.accentColor
        : theme.mutedColor.withValues(alpha: 0.35);
    final fillColor = isSelected
        ? theme.accentColor.withValues(alpha: 0.16)
        : theme.backgroundColor;
    final textColor = isSelected ? theme.digitColor : theme.mutedColor;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: fillColor,
          border: Border.all(color: borderColor, width: 1),
          borderRadius: const BorderRadius.all(Radius.circular(16)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: textColor,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}
