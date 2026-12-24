import 'package:flutter/material.dart';

/// Lightweight view-model record for one table's sync outcome.
///
/// Defined locally as a typedef so this widget stays decoupled from the sync
/// engine's internal summary model.
typedef SyncTableRow = ({String label, int pushed, int pulled, String? error});

/// Flat Keystone modal sheet displaying the latest sync result in plain words
/// along with a per-table breakdown.
class SyncSummarySheet extends StatelessWidget {
  const SyncSummarySheet({
    super.key,
    this.lastSyncedLabel,
    required this.summaryText,
    required this.rows,
    this.onSyncNow,
    this.isSyncing = false,
  });

  /// Formatted timestamp of the last sync, or `null` when never synced.
  final String? lastSyncedLabel;

  /// Plain-words summary sentence describing what happened during sync.
  final String summaryText;

  /// Per-table pushed/pulled counts or error details.
  final List<SyncTableRow> rows;

  /// Optional callback invoked when the user taps `Sync Now`.
  final VoidCallback? onSyncNow;

  /// Whether a sync is currently in progress.
  final bool isSyncing;

  /// Convenience helper to display [SyncSummarySheet] as a modal bottom sheet.
  static Future<void> show(
    BuildContext context, {
    String? lastSyncedLabel,
    required String summaryText,
    required List<SyncTableRow> rows,
    VoidCallback? onSyncNow,
    bool isSyncing = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SyncSummarySheet(
        lastSyncedLabel: lastSyncedLabel,
        summaryText: summaryText,
        rows: rows,
        onSyncNow: onSyncNow,
        isSyncing: isSyncing,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF141416) : const Color(0xFFFFFFFF);
    final rowBg = isDark ? const Color(0xFF1A1A1D) : const Color(0xFFF6F3EE);
    final hairline = isDark ? const Color(0xFF1E1E21) : const Color(0xFFE5E0D6);
    final bone = isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);
    final muted = isDark ? const Color(0xFF8E8C88) : const Color(0xFF6E6A63);
    final ember = isDark ? const Color(0xFFE05A2B) : const Color(0xFFC84B20);
    final errorColor = theme.colorScheme.error;

    final timestampText =
        (lastSyncedLabel != null && lastSyncedLabel!.trim().isNotEmpty)
            ? lastSyncedLabel!.trim()
            : 'Never synced';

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
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  'Last Sync',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: bone,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    timestampText,
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: muted,
                      fontWeight: FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: rowBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: hairline),
              ),
              child: Text(
                summaryText,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: bone,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Details by table',
              style: theme.textTheme.labelMedium?.copyWith(
                color: muted,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
            const SizedBox(height: 8),
            if (rows.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: hairline),
                ),
                child: Text(
                  'No table activity recorded yet.',
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              )
            else
              Flexible(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: hairline),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const ClampingScrollPhysics(),
                    itemCount: rows.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, thickness: 1, color: hairline),
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      final hasError =
                          row.error != null && row.error!.trim().isNotEmpty;
                      return Container(
                        color: sheetBg,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 3,
                              child: Text(
                                row.label,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: bone,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            if (hasError)
                              Expanded(
                                flex: 4,
                                child: Text(
                                  row.error!.trim(),
                                  textAlign: TextAlign.end,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: errorColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              )
                            else
                              Expanded(
                                flex: 4,
                                child: Text(
                                  '↑ ${row.pushed} pushed  ·  ↓ ${row.pulled} pulled',
                                  textAlign: TextAlign.end,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: muted,
                                    fontWeight: FontWeight.w500,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: bone,
                      side: BorderSide(color: hairline),
                      minimumSize: const Size(0, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Close'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: isSyncing ? null : onSyncNow,
                    style: FilledButton.styleFrom(
                      backgroundColor: ember,
                      foregroundColor: isDark
                          ? const Color(0xFF0D0D0E)
                          : const Color(0xFFFFFFFF),
                      minimumSize: const Size(0, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: isSyncing
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: isDark
                                  ? const Color(0xFF0D0D0E)
                                  : const Color(0xFFFFFFFF),
                            ),
                          )
                        : const Text('Sync Now'),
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
