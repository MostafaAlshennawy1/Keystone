import 'package:flutter/material.dart';

import 'keystone_haptics.dart';

/// Monochrome theme-adaptive floating snackbar with a one-tap undo action.
abstract final class UndoSnackBar {
  static void show(
    BuildContext context, {
    required String message,
    required VoidCallback onUndo,
    Duration duration = const Duration(seconds: 4),
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final background = isDark
        ? const Color(0xFFF2EFE9)
        : const Color(0xFF171614);
    final foreground = isDark
        ? const Color(0xFF0D0D0E)
        : const Color(0xFFF6F3EE);
    final borderColor = isDark
        ? const Color(0xFFDAD5CC)
        : const Color(0xFF2B2A27);

    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        duration: duration,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: borderColor, width: 1),
        ),
        content: Text(
          message,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w500,
          ),
        ),
        action: SnackBarAction(
          label: 'UNDO',
          textColor: foreground,
          backgroundColor: scheme.onSurface.withValues(alpha: 0),
          onPressed: () {
            KeystoneHaptics.light();
            onUndo();
          },
        ),
      ),
    );
  }
}
