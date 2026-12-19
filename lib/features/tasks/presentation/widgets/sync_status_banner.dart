import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/sync/sync_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/liquid_glass.dart';
import '../cubit/sync_state.dart';

/// Displays current network connectivity and synchronization status in a
/// translucent Liquid Glass banner.
class SyncStatusBanner extends StatelessWidget {
  const SyncStatusBanner({
    super.key,
    required this.syncState,
    this.onRetry,
    this.pendingCount = 0,
    this.onSignIn,
  });

  static final DateFormat _timeFormat = DateFormat.Hm();

  final SyncState syncState;
  final VoidCallback? onRetry;
  final int pendingCount;
  final VoidCallback? onSignIn;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: _buildBanner(context),
    );
  }

  Widget _buildBanner(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final statusColors = context.statusColors;

    if (!syncState.isOnline) {
      final accent = statusColors.pending;
      return _BannerContainer(
        key: const ValueKey('offline'),
        tintColor: accent,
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
            if (pendingCount > 0) ...[
              const SizedBox(width: 8),
              _StatusPill(label: '$pendingCount pending', color: accent),
            ],
          ],
        ),
      );
    }

    if (syncState.status == SyncStatus.syncing) {
      final accent = isDark ? Colors.blue.shade200 : Colors.blue.shade800;
      return _BannerContainer(
        key: const ValueKey('syncing'),
        tintColor: Colors.blue,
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
        key: const ValueKey('error'),
        tintColor: accent,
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

    if (!syncState.isAuthenticated) {
      final accent = theme.colorScheme.primary;
      return _BannerContainer(
        key: const ValueKey('local-mode'),
        tintColor: accent,
        child: Row(
          children: [
            Icon(Icons.cloud_queue_rounded, size: 18, color: accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Local mode — Sign in to cloud sync',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (onSignIn != null) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: onSignIn,
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Sign in'),
              ),
            ],
          ],
        ),
      );
    }

    if (pendingCount > 0) {
      final accent = statusColors.pending;
      return _BannerContainer(
        key: ValueKey('pending-$pendingCount'),
        tintColor: accent,
        child: Row(
          children: [
            Icon(Icons.cloud_upload_outlined, size: 18, color: accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$pendingCount pending ${pendingCount == 1 ? 'change' : 'changes'} ready to sync',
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
                child: const Text('Sync'),
              ),
            ],
          ],
        ),
      );
    }

    final accent = statusColors.synced;
    final lastSyncedAt = syncState.lastSyncedAt;
    final syncedLabel = lastSyncedAt != null
        ? 'All changes synced • ${_timeFormat.format(lastSyncedAt.toLocal())}'
        : 'All changes synced';

    return _BannerContainer(
      key: const ValueKey('synced'),
      tintColor: accent,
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

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.38)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _BannerContainer extends StatelessWidget {
  const _BannerContainer({
    super.key,
    required this.tintColor,
    required this.child,
  });

  final Color tintColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      enableBlur: false,
      borderRadius: 16,
      blurSigma: 12,
      tintColor: tintColor,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: child,
    );
  }
}
