import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/sync/sync_service.dart';
import '../cubit/sync_state.dart';

/// Displays current network connectivity and synchronization status.
class SyncStatusBanner extends StatelessWidget {
  const SyncStatusBanner({
    super.key,
    required this.syncState,
    this.onRetry,
  });

  final SyncState syncState;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (!syncState.isOnline) {
      final accent = isDark ? Colors.amber.shade300 : Colors.amber.shade900;
      return _BannerContainer(
        backgroundColor: Colors.amber.withValues(alpha: isDark ? 0.16 : 0.14),
        borderColor: Colors.amber.withValues(alpha: 0.45),
        child: Row(
          children: [
            Icon(Icons.cloud_off_rounded, size: 18, color: accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Offline Mode — Changes saved locally',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (syncState.status == SyncStatus.syncing) {
      final accent = isDark ? Colors.blue.shade200 : Colors.blue.shade800;
      return _BannerContainer(
        backgroundColor: Colors.blue.withValues(alpha: isDark ? 0.16 : 0.10),
        borderColor: Colors.blue.withValues(alpha: 0.35),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.sync_rounded, size: 18, color: accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Syncing pending changes...',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                minHeight: 3,
                color: accent,
                backgroundColor: Colors.blue.withValues(alpha: 0.2),
              ),
            ),
          ],
        ),
      );
    }

    if (syncState.status == SyncStatus.error) {
      final accent = theme.colorScheme.error;
      final message = syncState.errorMessage?.trim();
      return _BannerContainer(
        backgroundColor: accent.withValues(alpha: isDark ? 0.18 : 0.10),
        borderColor: accent.withValues(alpha: 0.4),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, size: 18, color: accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message != null && message.isNotEmpty
                    ? message
                    : 'Sync failed. Please try again.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Retry'),
              ),
            ],
          ],
        ),
      );
    }

    final accent = isDark ? Colors.green.shade300 : Colors.green.shade800;
    final lastSyncedAt = syncState.lastSyncedAt;
    final syncedLabel = lastSyncedAt != null
        ? 'All changes synced • ${DateFormat.Hm().format(lastSyncedAt.toLocal())}'
        : 'All changes synced';

    return _BannerContainer(
      backgroundColor: Colors.green.withValues(alpha: isDark ? 0.14 : 0.10),
      borderColor: Colors.green.withValues(alpha: 0.3),
      child: Row(
        children: [
          Icon(Icons.cloud_done_outlined, size: 18, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              syncedLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: accent,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerContainer extends StatelessWidget {
  const _BannerContainer({
    required this.backgroundColor,
    required this.borderColor,
    required this.child,
  });

  final Color backgroundColor;
  final Color borderColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: child,
    );
  }
}
