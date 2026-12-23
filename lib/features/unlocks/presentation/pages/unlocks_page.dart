import 'package:flutter/material.dart';

import '../../domain/unlock_evaluator.dart';

/// Flat Carbon / Bone / Ember screen displaying available points, current tier,
/// permanent tier unlocks, and timed 7-day shop rentals.
class UnlocksPage extends StatelessWidget {
  const UnlocksPage({
    super.key,
    required this.availablePoints,
    required this.lifetimePoints,
    required this.currentRating,
    required this.tierName,
    this.activeUnlockIds = const <String>{},
    this.catalogue = UnlockEvaluator.catalogue,
    this.onRent,
  });

  static const Color _bgColor = Color(0xFF0D0D0E);
  static const Color _surfaceColor = Color(0xFF141416);
  static const Color _elevatedSurfaceColor = Color(0xFF1A1A1D);
  static const Color _hairlineColor = Color(0xFF1E1E21);
  static const Color _boneTextColor = Color(0xFFF2EFE9);
  static const Color _mutedTextColor = Color(0xFF8E8C88);
  static const Color _emberColor = Color(0xFFE05A2B);

  final int availablePoints;
  final int lifetimePoints;
  final int currentRating;
  final String tierName;
  final Set<String> activeUnlockIds;
  final List<UnlockItem> catalogue;
  final ValueChanged<UnlockItem>? onRent;

  @override
  Widget build(BuildContext context) {
    final tierItems = catalogue
        .where((item) => item.kind == UnlockItem.kindTier)
        .toList(growable: false);
    final shopItems = catalogue
        .where((item) => item.kind == UnlockItem.kindShop)
        .toList(growable: false);

    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _bgColor,
        foregroundColor: _boneTextColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          'Unlocks',
          style: TextStyle(
            color: _boneTextColor,
            fontSize: 18,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: _hairlineColor),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _PointsSummaryCard(
            availablePoints: availablePoints,
            lifetimePoints: lifetimePoints,
            currentRating: currentRating,
            tierName: tierName,
          ),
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
                  const Divider(height: 1, thickness: 1, color: _hairlineColor),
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
                  isOwned: activeUnlockIds.contains(shopItems[i].id),
                  canAfford: availablePoints >= shopItems[i].costPoints,
                  onRent: onRent == null ? null : () => onRent!(shopItems[i]),
                ),
                if (i < shopItems.length - 1)
                  const Divider(height: 1, thickness: 1, color: _hairlineColor),
              ],
            ],
          ),
        ],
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
  });

  final int availablePoints;
  final int lifetimePoints;
  final int currentRating;
  final String tierName;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: UnlocksPage._surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: UnlocksPage._hairlineColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'AVAILABLE POINTS',
                  style: TextStyle(
                    color: UnlocksPage._mutedTextColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: UnlocksPage._elevatedSurfaceColor,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: UnlocksPage._hairlineColor),
                ),
                child: Text(
                  '$tierName · $currentRating',
                  style: const TextStyle(
                    color: UnlocksPage._boneTextColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '$availablePoints',
            style: const TextStyle(
              color: UnlocksPage._boneTextColor,
              fontSize: 36,
              fontWeight: FontWeight.w700,
              letterSpacing: -1.0,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$lifetimePoints lifetime points',
            style: const TextStyle(
              color: UnlocksPage._mutedTextColor,
              fontSize: 13,
            ),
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
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(
        title,
        style: const TextStyle(
          color: UnlocksPage._mutedTextColor,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.1,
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
    return Container(
      decoration: BoxDecoration(
        color: UnlocksPage._surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: UnlocksPage._hairlineColor),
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
    final requirement = item.requiredRating == null
        ? 'Permanent unlock'
        : 'Requires ${item.requiredRating} rating';

    return Padding(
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
                    color: isUnlocked
                        ? UnlocksPage._boneTextColor
                        : UnlocksPage._mutedTextColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  requirement,
                  style: const TextStyle(
                    color: UnlocksPage._mutedTextColor,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: isUnlocked
                  ? UnlocksPage._elevatedSurfaceColor
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: UnlocksPage._hairlineColor),
            ),
            child: Text(
              isUnlocked ? 'Owned' : 'Locked',
              style: TextStyle(
                color: isUnlocked
                    ? UnlocksPage._boneTextColor
                    : UnlocksPage._mutedTextColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShopRentalRow extends StatelessWidget {
  const _ShopRentalRow({
    required this.item,
    required this.isOwned,
    required this.canAfford,
    required this.onRent,
  });

  final UnlockItem item;
  final bool isOwned;
  final bool canAfford;
  final VoidCallback? onRent;

  @override
  Widget build(BuildContext context) {
    final subtitle = '${item.costPoints} pts · ${item.rentalDays ?? 7}-day rental';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: const TextStyle(
                    color: UnlocksPage._boneTextColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: UnlocksPage._mutedTextColor,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (isOwned)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: UnlocksPage._elevatedSurfaceColor,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: UnlocksPage._hairlineColor),
              ),
              child: const Text(
                'Owned',
                style: TextStyle(
                  color: UnlocksPage._boneTextColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            FilledButton(
              onPressed: canAfford ? onRent : null,
              style: FilledButton.styleFrom(
                backgroundColor: UnlocksPage._emberColor,
                foregroundColor: UnlocksPage._bgColor,
                disabledBackgroundColor: UnlocksPage._elevatedSurfaceColor,
                disabledForegroundColor: UnlocksPage._mutedTextColor,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                minimumSize: const Size(64, 34),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Rent'),
            ),
        ],
      ),
    );
  }
}
