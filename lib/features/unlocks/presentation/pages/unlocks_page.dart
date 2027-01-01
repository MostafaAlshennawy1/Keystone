import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../progress/domain/progress_rules.dart';
import '../../../progress/presentation/widgets/annual_activity_heatmap.dart';
import '../../domain/unlock_evaluator.dart';
import '../cubit/unlocks_cubit.dart';
import '../cubit/unlocks_state.dart';
import '../widgets/unlock_preview_sheet.dart';

/// Flat Carbon / Bone / Ember screen displaying available points, current tier,
/// permanent tier unlocks, and timed 7-day shop rentals with Rent / Own actions.
class UnlocksPage extends StatelessWidget {
  const UnlocksPage({
    super.key,
    required this.availablePoints,
    required this.lifetimePoints,
    required this.currentRating,
    required this.tierName,
    this.activeUnlockIds = const <String>{},
    this.permanentlyOwnedIds = const <String>{},
    this.rentalExpiries = const <String, DateTime>{},
    this.catalogue = UnlockEvaluator.catalogue,
    this.isWaitingForFullSync = false,
    this.heatmapDays = const <DailyStatsRecord>[],
    this.onRent,
    this.onOwn,
  });

  /// Convenience factory that renders live state from an ancestor
  /// [UnlocksCubit].
  static Widget connected({Key? key}) => UnlocksConnectedPage(key: key);

  final int availablePoints;
  final int lifetimePoints;
  final int currentRating;
  final String tierName;
  final Set<String> activeUnlockIds;
  final Set<String> permanentlyOwnedIds;
  final Map<String, DateTime> rentalExpiries;
  final List<UnlockItem> catalogue;
  final bool isWaitingForFullSync;
  final List<DailyStatsRecord> heatmapDays;
  final ValueChanged<UnlockItem>? onRent;
  final ValueChanged<UnlockItem>? onOwn;

  static int defaultOwnCost(UnlockItem item) => item.costPoints * 3 + 10;

  static String _formatNumber(int value) {
    final isNegative = value < 0;
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(digits[i]);
    }
    return isNegative ? '-$buffer' : buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = (onRent == null || onOwn == null)
        ? context.read<UnlocksCubit?>()
        : null;
    final effectiveOnRent =
        onRent ?? (cubit == null ? null : (item) => cubit.rentItem(item));
    final effectiveOnOwn =
        onOwn ?? (cubit == null ? null : (item) => cubit.ownItem(item));

    final tierItems = catalogue
        .where((item) => item.kind == UnlockItem.kindTier)
        .toList(growable: false);
    final shopItems = catalogue
        .where((item) => item.kind == UnlockItem.kindShop)
        .toList(growable: false);

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bgColor = theme.scaffoldBackgroundColor;
    final hairlineColor = theme.dividerColor;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        foregroundColor: cs.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          'Unlocks',
          style: TextStyle(
            color: cs.onSurface,
            fontSize: 18,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: hairlineColor),
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
            children: [
          _PointsSummaryCard(
            availablePoints: availablePoints,
            lifetimePoints: lifetimePoints,
            currentRating: currentRating,
            tierName: tierName,
            hasBadgeFrame: activeUnlockIds.contains('badge.frame'),
            hasWidgetAccent: activeUnlockIds.contains('widget.accent'),
          ),
          if (isWaitingForFullSync) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: hairlineColor),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.sync_problem_rounded,
                    size: 16,
                    color: cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Waiting for a full sync — showing your last saved score.',
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (heatmapDays.isNotEmpty) ...[
            const SizedBox(height: 16),
            AnnualActivityHeatmap(
              days: heatmapDays,
              today: DateTime.now(),
            ),
          ],
          const SizedBox(height: 24),
          const _SectionHeader(title: 'TIER UNLOCKS'),
          const SizedBox(height: 8),
          _FlatGroupCard(
            children: [
              for (var i = 0; i < tierItems.length; i++) ...[
                _TierUnlockRow(
                  item: tierItems[i],
                  isUnlocked:
                      activeUnlockIds.contains(tierItems[i].id) ||
                      (tierItems[i].requiredRating != null &&
                          currentRating >= tierItems[i].requiredRating!),
                ),
                if (i < tierItems.length - 1)
                  Divider(height: 1, thickness: 1, color: hairlineColor),
              ],
            ],
          ),
          const SizedBox(height: 24),
          const _SectionHeader(title: '7-DAY SHOP RENTALS'),
          const SizedBox(height: 8),
          _FlatGroupCard(
            children: [
              for (var i = 0; i < shopItems.length; i++) ...[
                _ShopRentalRow(
                  item: shopItems[i],
                  ownCost: defaultOwnCost(shopItems[i]),
                  availablePoints: availablePoints,
                  isOwned:
                      permanentlyOwnedIds.contains(shopItems[i].id) ||
                      (activeUnlockIds.contains(shopItems[i].id) &&
                          !rentalExpiries.containsKey(shopItems[i].id)),
                  rentalExpiry: rentalExpiries[shopItems[i].id],
                  canAffordRent: availablePoints >= shopItems[i].costPoints,
                  canAffordOwn: availablePoints >= defaultOwnCost(shopItems[i]),
                  onRent: effectiveOnRent == null
                      ? null
                      : () => effectiveOnRent(shopItems[i]),
                  onOwn: effectiveOnOwn == null
                      ? null
                      : () => effectiveOnOwn(shopItems[i]),
                ),
                if (i < shopItems.length - 1)
                  Divider(height: 1, thickness: 1, color: hairlineColor),
              ],
            ],
          ),
        ],
      ),
        ),
      ),
    );
  }
}

class _PointsSummaryCard extends StatelessWidget {
  const _PointsSummaryCard({
    required this.availablePoints,
    required this.lifetimePoints,
    required this.currentRating,
    required this.tierName,
    this.hasBadgeFrame = false,
    this.hasWidgetAccent = false,
  });

  final int availablePoints;
  final int lifetimePoints;
  final int currentRating;
  final String tierName;
  final bool hasBadgeFrame;
  final bool hasWidgetAccent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hairlineColor = theme.dividerColor;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: hairlineColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'AVAILABLE POINTS',
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      UnlocksPage._formatNumber(availablePoints),
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.6,
                        height: 1.1,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      '· $lifetimePoints lifetime',
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 13,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Builder(
            builder: (context) {
              final accent = Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFFE5A93B)
                  : const Color(0xFFB7791F);
              final pill = Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: hasWidgetAccent ? accent : hairlineColor,
                  ),
                ),
                child: Text(
                  '$tierName · ${UnlocksPage._formatNumber(currentRating)}',
                  style: TextStyle(
                    color: hasWidgetAccent ? accent : cs.secondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              );
              if (!hasBadgeFrame) return pill;
              return Container(
                key: const Key('badge_frame_unlocks'),
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: hasWidgetAccent
                        ? accent.withValues(alpha: 0.65)
                        : cs.onSurface.withValues(alpha: 0.45),
                    width: 1,
                  ),
                ),
                child: pill,
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(
        title,
        style: TextStyle(
          color: cs.onSurfaceVariant,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.0,
        ),
      ),
    );
  }
}

class _FlatGroupCard extends StatelessWidget {
  const _FlatGroupCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(children: children),
    );
  }
}

class _TierUnlockRow extends StatelessWidget {
  const _TierUnlockRow({required this.item, required this.isUnlocked});

  final UnlockItem item;
  final bool isUnlocked;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final subtitle = item.requiredRating == null
        ? 'Permanent unlock'
        : 'Permanent · ${UnlocksPage._formatNumber(item.requiredRating!)} rating';

    return InkWell(
      onTap: () => UnlockPreviewSheet.show(
        context,
        item: item,
        isUnlocked: isUnlocked,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: TextStyle(
                      color: cs.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 12,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (isUnlocked)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: cs.primary.withValues(alpha: 0.30)),
                ),
                child: Text(
                  'Unlocked',
                  style: TextStyle(
                    color: cs.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            else
              Text(
                item.requiredRating == null
                    ? 'Locked'
                    : 'Requires ${UnlocksPage._formatNumber(item.requiredRating!)}',
                style: TextStyle(
                  color: cs.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Connects [UnlocksPage] to an ancestor [UnlocksCubit].
class UnlocksConnectedPage extends StatelessWidget {
  const UnlocksConnectedPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<UnlocksCubit, UnlocksState>(
      listenWhen: (previous, current) =>
          current is UnlocksLoaded &&
          current.feedbackMessage != null &&
          (previous is! UnlocksLoaded ||
              previous.feedbackMessage != current.feedbackMessage),
      listener: (context, state) {
        if (state is! UnlocksLoaded || state.feedbackMessage == null) return;
        final cs = Theme.of(context).colorScheme;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                state.feedbackMessage!,
                style: TextStyle(color: cs.onSurface),
              ),
              backgroundColor: cs.surfaceContainerHighest,
              behavior: SnackBarBehavior.floating,
            ),
          );
        context.read<UnlocksCubit>().clearFeedback();
      },
      builder: (context, state) {
        final theme = Theme.of(context);
        final cs = theme.colorScheme;
        if (state is UnlocksInitial || state is UnlocksLoading) {
          return Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            body: Center(
              child: CircularProgressIndicator(
                color: cs.primary,
                strokeWidth: 2,
              ),
            ),
          );
        }
        if (state is UnlocksError) {
          return Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            appBar: AppBar(
              backgroundColor: theme.scaffoldBackgroundColor,
              foregroundColor: cs.onSurface,
              elevation: 0,
              title: const Text('Unlocks'),
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      state.message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => context.read<UnlocksCubit>().load(),
                      style: FilledButton.styleFrom(
                        backgroundColor: cs.primary,
                        foregroundColor: cs.onPrimary,
                        elevation: 0,
                        shape: const StadiumBorder(),
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        final loaded = state as UnlocksLoaded;
        final cubit = context.read<UnlocksCubit>();
        return UnlocksPage(
          availablePoints: loaded.availablePoints,
          lifetimePoints: loaded.lifetimePoints,
          currentRating: loaded.summary.currentRating,
          tierName: loaded.summary.tierName,
          activeUnlockIds: loaded.activeUnlockIds,
          permanentlyOwnedIds: loaded.permanentlyOwnedIds,
          rentalExpiries: loaded.rentalExpiries,
          isWaitingForFullSync: cubit.isWaitingForFullSync,
          heatmapDays: loaded.summary.days,
          onRent: cubit.rentItem,
          onOwn: cubit.ownItem,
        );
      },
    );
  }
}

class _ShopRentalRow extends StatelessWidget {
  const _ShopRentalRow({
    required this.item,
    required this.ownCost,
    required this.availablePoints,
    required this.isOwned,
    required this.rentalExpiry,
    required this.canAffordRent,
    required this.canAffordOwn,
    required this.onRent,
    required this.onOwn,
  });

  final UnlockItem item;
  final int ownCost;
  final int availablePoints;
  final bool isOwned;
  final DateTime? rentalExpiry;
  final bool canAffordRent;
  final bool canAffordOwn;
  final VoidCallback? onRent;
  final VoidCallback? onOwn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hairlineColor = theme.dividerColor;
    final days = item.rentalDays ?? 7;
    final subtitle = '${item.costPoints} pts / ${days}d · $ownCost pts own';
    final isRented = !isOwned && rentalExpiry != null;
    final daysLeft = isRented
        ? ((rentalExpiry!.toUtc().difference(DateTime.now().toUtc()).inHours) /
                  24)
              .ceil()
              .clamp(1, 999)
        : 0;

    Future<void> confirmAndRun({
      required String title,
      required String message,
      required String actionLabel,
      required VoidCallback action,
    }) async {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dc) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dc).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dc).pop(true),
              child: Text(actionLabel),
            ),
          ],
        ),
      );
      if (ok == true) action();
    }

    final confirmRent = onRent == null
        ? null
        : () => confirmAndRun(
              title: 'Rent ${item.title}?',
              message:
                  'Spend ${item.costPoints} points to rent ${item.title} for $days days?',
              actionLabel: 'Rent (${item.costPoints})',
              action: onRent!,
            );

    final confirmOwn = onOwn == null
        ? null
        : () => confirmAndRun(
              title: 'Own ${item.title}?',
              message: 'Spend $ownCost points to permanently own ${item.title}?',
              actionLabel: 'Own ($ownCost)',
              action: onOwn!,
            );

    return InkWell(
      onTap: () => UnlockPreviewSheet.show(
        context,
        item: item,
        isUnlocked: isOwned || isRented,
        isOwned: isOwned,
        ownCost: ownCost,
        canAffordRent: canAffordRent && !isRented,
        canAffordOwn: canAffordOwn,
        onRent: confirmRent,
        onOwn: confirmOwn,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: TextStyle(
                      color: cs.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 12,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (!isOwned && (!canAffordRent || !canAffordOwn)) ...[
                    const SizedBox(height: 4),
                    Text(
                      // Item 44: explain exact shortfall when a purchase is disabled.
                      !isRented && !canAffordRent
                          ? 'Need ${item.costPoints - availablePoints} more pts to rent'
                          : 'Need ${ownCost - availablePoints} more pts to own',
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 11,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                  if (isRented) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: cs.primary.withValues(alpha: 0.30),
                        ),
                      ),
                      child: Text(
                        'Rented · ${daysLeft}d left',
                        style: TextStyle(
                          color: cs.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (isOwned)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: hairlineColor),
                ),
                child: Text(
                  'Owned',
                  style: TextStyle(
                    color: cs.secondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            else
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  FilledButton(
                    onPressed: (!isRented && canAffordRent && onRent != null)
                        ? () async {
                            // Item 31: confirm spend naming item and cost.
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (dc) => AlertDialog(
                                title: Text('Rent ${item.title}?'),
                                content: Text(
                                  'Spend ${item.costPoints} points to rent '
                                  '${item.title} for $days days?',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(dc).pop(false),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.of(dc).pop(true),
                                    child: Text('Rent (${item.costPoints})'),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true) onRent!();
                          }
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: cs.surfaceContainerHighest,
                      foregroundColor: cs.onSurface,
                      disabledBackgroundColor: cs.surfaceContainerHighest,
                      disabledForegroundColor: cs.onSurfaceVariant,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      minimumSize: const Size(56, 48),
                      tapTargetSize: MaterialTapTargetSize.padded,
                      shape: StadiumBorder(
                        side: BorderSide(color: hairlineColor),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('Rent'),
                  ),
                  FilledButton(
                    onPressed: (canAffordOwn && onOwn != null)
                        ? () async {
                            // Item 31: confirm spend naming item and cost.
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (dc) => AlertDialog(
                                title: Text('Own ${item.title}?'),
                                content: Text(
                                  'Spend $ownCost points to permanently own '
                                  '${item.title}?',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(dc).pop(false),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.of(dc).pop(true),
                                    child: Text('Own ($ownCost)'),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true) onOwn!();
                          }
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: cs.primary,
                      foregroundColor: cs.onPrimary,
                      disabledBackgroundColor: cs.surfaceContainerHighest,
                      disabledForegroundColor: cs.onSurfaceVariant,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      minimumSize: const Size(56, 48),
                      tapTargetSize: MaterialTapTargetSize.padded,
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('Own'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
