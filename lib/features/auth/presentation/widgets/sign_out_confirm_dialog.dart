import 'package:flutter/material.dart';

import '../cubit/auth_cubit.dart';

/// Shared single-confirmation sign-out flow (Item 1).
///
/// 1. Pushes all pending local changes via [AuthCubit.prepareSignOut].
/// 2. Shows exactly ONE confirmation dialog naming any unsynced data kinds
///    and counts (or reassuring the user that everything is synced) and
///    explaining that local data stays intact on this device.
/// 3. Calls [AuthCubit.logout] only if the user confirms.
Future<bool> confirmAndSignOut(
  BuildContext context,
  AuthCubit authCubit,
) async {
  final report = await authCubit.prepareSignOut();
  if (!context.mounted) return false;

  final String title;
  final String body;
  if (report.hasUnsyncedData) {
    final summary = report.formatSummary();
    title = 'Unsynced changes remaining';
    body =
        'Could not finish syncing: $summary. '
        'Your local data for this account will stay safely on this device '
        'and will be restored when you sign back in. Sign out anyway?';
  } else if (report.pushError != null) {
    title = 'Could not sync before signing out';
    body =
        'Some changes could not be checked with the server right now. '
        'Your local data for this account will stay safely on this device '
        'and will be restored when you sign back in. Sign out anyway?';
  } else {
    title = 'Sign out?';
    body =
        'All changes are synced. Your local copy stays on this device until '
        'you delete your account.';
  }

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final colorScheme = Theme.of(dialogContext).colorScheme;
      return AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign Out'),
          ),
        ],
      );
    },
  );

  if (confirmed != true || !context.mounted) return false;
  await authCubit.logout();
  return true;
}
