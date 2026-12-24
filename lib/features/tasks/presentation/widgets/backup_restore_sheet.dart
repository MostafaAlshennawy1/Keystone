import 'package:flutter/material.dart';

/// Flat Keystone modal sheet for exporting and restoring a single `.json`
/// backup file containing tasks, focus sessions, daily plan, stats, unlocks,
/// and optional module data.
class BackupRestoreSheet extends StatefulWidget {
  const BackupRestoreSheet({
    super.key,
    required this.onSaveBackup,
    required this.onRestoreBackup,
  });

  /// Invoked when the user taps `Save Backup (.json)`.
  ///
  /// Returns `true` when the backup was saved, or `false` when cancelled.
  final Future<bool> Function() onSaveBackup;

  /// Invoked when the user taps `Restore from File (.json)`.
  ///
  /// Receives `true` when `Replace` mode is selected, or `false` for `Merge`.
  /// Returns a plain-words summary string on completion, or `null` if
  /// cancelled.
  final Future<String?> Function(bool replaceMode) onRestoreBackup;

  /// Convenience helper to display [BackupRestoreSheet] as a modal bottom sheet.
  static Future<void> show(
    BuildContext context, {
    required Future<bool> Function() onSaveBackup,
    required Future<String?> Function(bool replaceMode) onRestoreBackup,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BackupRestoreSheet(
        onSaveBackup: onSaveBackup,
        onRestoreBackup: onRestoreBackup,
      ),
    );
  }

  @override
  State<BackupRestoreSheet> createState() => _BackupRestoreSheetState();
}

enum _MessageTone { neutral, success, error }

class _BackupRestoreSheetState extends State<BackupRestoreSheet> {
  bool _replaceMode = false;
  bool _isBusy = false;
  String? _statusMessage;
  _MessageTone _statusTone = _MessageTone.neutral;

  Future<void> _handleSave() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });

    try {
      final saved = await widget.onSaveBackup();
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        if (saved) {
          _statusMessage = 'Backup saved successfully.';
          _statusTone = _MessageTone.success;
        } else {
          _statusMessage = 'Backup cancelled.';
          _statusTone = _MessageTone.neutral;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _statusMessage = 'Backup failed: $e';
        _statusTone = _MessageTone.error;
      });
    }
  }

  Future<void> _handleRestore() async {
    if (_isBusy) return;

    if (_replaceMode) {
      final confirmed = await _confirmReplace();
      if (!confirmed || !mounted) return;
    }

    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });

    try {
      final summary = await widget.onRestoreBackup(_replaceMode);
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        if (summary != null && summary.trim().isNotEmpty) {
          _statusMessage = summary.trim();
          _statusTone = _MessageTone.success;
        } else {
          _statusMessage = 'Restore cancelled.';
          _statusTone = _MessageTone.neutral;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _statusMessage = 'Restore failed: $e';
        _statusTone = _MessageTone.error;
      });
    }
  }

  Future<bool> _confirmReplace() async {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final dialogBg = isDark ? const Color(0xFF1A1A1D) : const Color(0xFFFFFFFF);
    final hairline = isDark ? const Color(0xFF1E1E21) : const Color(0xFFE5E0D6);
    final bone = isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);
    final muted = isDark ? const Color(0xFF8E8C88) : const Color(0xFF6E6A63);
    final errorColor = theme.colorScheme.error;

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: dialogBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: hairline),
        ),
        title: Text(
          'Replace all local data?',
          style: theme.textTheme.titleMedium?.copyWith(
            color: bone,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'This will overwrite all existing local data with the contents of the selected backup file.',
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            style: TextButton.styleFrom(foregroundColor: muted),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: errorColor,
              foregroundColor: theme.colorScheme.onError,
              minimumSize: const Size(0, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF141416) : const Color(0xFFFFFFFF);
    final surfaceAlt =
        isDark ? const Color(0xFF1A1A1D) : const Color(0xFFF6F3EE);
    final hairline = isDark ? const Color(0xFF1E1E21) : const Color(0xFFE5E0D6);
    final bone = isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);
    final muted = isDark ? const Color(0xFF8E8C88) : const Color(0xFF6E6A63);
    final ember = isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);
    final onEmber =
        isDark ? const Color(0xFF0D0D0E) : const Color(0xFFFFFFFF);

    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border(
            top: BorderSide(color: hairline),
            left: BorderSide(color: hairline),
            right: BorderSide(color: hairline),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: hairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Backup & Restore',
              style: theme.textTheme.titleMedium?.copyWith(
                color: bone,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Saves a single .json file containing your tasks, focus sessions, daily plan, stats, unlocks, and optional module data.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: muted,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _isBusy ? null : _handleSave,
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text('Save Backup (.json)'),
              style: FilledButton.styleFrom(
                backgroundColor: ember,
                foregroundColor: onEmber,
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Divider(height: 1, thickness: 1, color: hairline),
            const SizedBox(height: 16),
            Text(
              'Restore mode',
              style: theme.textTheme.labelMedium?.copyWith(
                color: muted,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: surfaceAlt,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: hairline),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ModeOption(
                      label: 'Merge',
                      subtitle: 'Keep existing + add newer',
                      selected: !_replaceMode,
                      enabled: !_isBusy,
                      selectedBg: sheetBg,
                      hairline: hairline,
                      bone: bone,
                      muted: muted,
                      onTap: () => setState(() => _replaceMode = false),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _ModeOption(
                      label: 'Replace',
                      subtitle: 'Overwrite all local data',
                      selected: _replaceMode,
                      enabled: !_isBusy,
                      selectedBg: sheetBg,
                      hairline: hairline,
                      bone: bone,
                      muted: muted,
                      onTap: () => setState(() => _replaceMode = true),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _isBusy ? null : _handleRestore,
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: const Text('Restore from File (.json)'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _replaceMode ? theme.colorScheme.error : bone,
                side: BorderSide(
                  color: _replaceMode ? theme.colorScheme.error : hairline,
                ),
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            if (_isBusy) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  minHeight: 3,
                  color: ember,
                  backgroundColor: surfaceAlt,
                ),
              ),
            ],
            if (_statusMessage != null) ...[
              const SizedBox(height: 14),
              _StatusMessageBox(
                message: _statusMessage!,
                tone: _statusTone,
                surfaceAlt: surfaceAlt,
                hairline: hairline,
                bone: bone,
                muted: muted,
                errorColor: theme.colorScheme.error,
                successColor: isDark
                    ? const Color(0xFF6EE7B7)
                    : const Color(0xFF15803D),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.selectedBg,
    required this.hairline,
    required this.bone,
    required this.muted,
    required this.onTap,
  });

  final String label;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final Color selectedBg;
  final Color hairline;
  final Color bone;
  final Color muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected ? selectedBg : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? hairline : Colors.transparent,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: selected ? bone : muted,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: muted,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusMessageBox extends StatelessWidget {
  const _StatusMessageBox({
    required this.message,
    required this.tone,
    required this.surfaceAlt,
    required this.hairline,
    required this.bone,
    required this.muted,
    required this.errorColor,
    required this.successColor,
  });

  final String message;
  final _MessageTone tone;
  final Color surfaceAlt;
  final Color hairline;
  final Color bone;
  final Color muted;
  final Color errorColor;
  final Color successColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final Color accent;
    final IconData icon;
    switch (tone) {
      case _MessageTone.success:
        accent = successColor;
        icon = Icons.check_circle_outline_rounded;
      case _MessageTone.error:
        accent = errorColor;
        icon = Icons.error_outline_rounded;
      case _MessageTone.neutral:
        accent = muted;
        icon = Icons.info_outline_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: surfaceAlt,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: tone == _MessageTone.neutral
              ? hairline
              : accent.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: tone == _MessageTone.error ? errorColor : bone,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
