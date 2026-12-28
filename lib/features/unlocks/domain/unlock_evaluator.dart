import 'package:equatable/equatable.dart';

/// Static catalogue entry for a tier reward or timed shop rental.
class UnlockItem extends Equatable {
  const UnlockItem({
    required this.id,
    required this.title,
    required this.kind,
    this.requiredRating,
    required this.costPoints,
    this.rentalDays,
  });

  static const String kindTier = 'tier';
  static const String kindShop = 'shop';

  final String id;
  final String title;
  final String kind;
  final int? requiredRating;
  final int costPoints;
  final int? rentalDays;

  bool get isRental => rentalDays != null;

  @override
  List<Object?> get props => [
    id,
    title,
    kind,
    requiredRating,
    costPoints,
    rentalDays,
  ];
}

/// Persisted user unlock or active/expired shop rental record.
class UnlockRecord extends Equatable {
  const UnlockRecord({
    required this.id,
    required this.kind,
    required this.costPoints,
    required this.unlockedAt,
    this.expiresAt,
  });

  final String id;
  final String kind;
  final int costPoints;
  final DateTime unlockedAt;
  final DateTime? expiresAt;

  bool isActiveAt(DateTime now) {
    final expiry = expiresAt;
    if (expiry == null) return true;
    return expiry.toUtc().isAfter(now.toUtc());
  }

  @override
  List<Object?> get props => [id, kind, costPoints, unlockedAt, expiresAt];
}

/// Fixed unlock catalogue and pure evaluator for active unlocks and point balance.
abstract final class UnlockEvaluator {
  static const List<UnlockItem> catalogue = <UnlockItem>[
    // Permanent rating-tier unlocks
    UnlockItem(
      id: 'focus.dim',
      title: 'Dim Focus Mode',
      kind: UnlockItem.kindTier,
      requiredRating: 900,
      costPoints: 0,
    ),
    UnlockItem(
      id: 'block.25',
      title: '25m Focus Block',
      kind: UnlockItem.kindTier,
      requiredRating: 900,
      costPoints: 0,
    ),
    UnlockItem(
      id: 'theme.norse',
      title: 'Norse Theme',
      kind: UnlockItem.kindTier,
      requiredRating: 1000,
      costPoints: 0,
    ),
    UnlockItem(
      id: 'widget.streak',
      title: 'Streak Widget',
      kind: UnlockItem.kindTier,
      requiredRating: 1000,
      costPoints: 0,
    ),
    UnlockItem(
      id: 'block.90',
      title: '90m Deep Block',
      kind: UnlockItem.kindTier,
      requiredRating: 1100,
      costPoints: 0,
    ),
    UnlockItem(
      id: 'widget.ring',
      title: 'Progress Ring Widget',
      kind: UnlockItem.kindTier,
      requiredRating: 1100,
      costPoints: 0,
    ),
    UnlockItem(
      id: 'theme.eighties',
      title: 'Eighties Theme',
      kind: UnlockItem.kindTier,
      requiredRating: 1200,
      costPoints: 0,
    ),
    UnlockItem(
      id: 'sound.crystal',
      title: 'Crystal Ping Sound Pack',
      kind: UnlockItem.kindTier,
      requiredRating: 1000,
      costPoints: 0,
    ),
    UnlockItem(
      id: 'theme.citadel',
      title: 'Citadel Theme',
      kind: UnlockItem.kindTier,
      requiredRating: 1050,
      costPoints: 0,
    ),
    UnlockItem(
      id: 'sound.wood',
      title: 'Warm Wood Sound Pack',
      kind: UnlockItem.kindTier,
      requiredRating: 1100,
      costPoints: 0,
    ),
    UnlockItem(
      id: 'theme.terminal',
      title: 'Amber CRT Theme',
      kind: UnlockItem.kindTier,
      requiredRating: 1150,
      costPoints: 0,
    ),
    UnlockItem(
      id: 'theme.rain',
      title: 'Midnight Rain Theme',
      kind: UnlockItem.kindTier,
      requiredRating: 1250,
      costPoints: 0,
    ),
    // Timed 7-day shop rentals
    UnlockItem(
      id: 'theme.rental.norse',
      title: 'Norse Theme (7d Rental)',
      kind: UnlockItem.kindShop,
      costPoints: 20,
      rentalDays: 7,
    ),
    UnlockItem(
      id: 'theme.rental.eighties',
      title: 'Eighties Theme (7d Rental)',
      kind: UnlockItem.kindShop,
      costPoints: 20,
      rentalDays: 7,
    ),
    UnlockItem(
      id: 'theme.rental.arcade',
      title: 'Star Arcade Theme (7d Rental)',
      kind: UnlockItem.kindShop,
      costPoints: 20,
      rentalDays: 7,
    ),
    UnlockItem(
      id: 'theme.rental.dune',
      title: 'Golden Dune Theme (7d Rental)',
      kind: UnlockItem.kindShop,
      costPoints: 15,
      rentalDays: 7,
    ),
    UnlockItem(
      id: 'theme.rental.candle',
      title: 'Candlelight Theme (7d Rental)',
      kind: UnlockItem.kindShop,
      costPoints: 15,
      rentalDays: 7,
    ),
    UnlockItem(
      id: 'sound.retro8bit',
      title: 'Retro 8-Bit Sound Pack (7d)',
      kind: UnlockItem.kindShop,
      costPoints: 15,
      rentalDays: 7,
    ),
    UnlockItem(
      id: 'sound.analog',
      title: 'Analog Click Sound Pack (7d)',
      kind: UnlockItem.kindShop,
      costPoints: 15,
      rentalDays: 7,
    ),
    UnlockItem(
      id: 'widget.accent',
      title: 'Widget Accent Pack (7d)',
      kind: UnlockItem.kindShop,
      costPoints: 10,
      rentalDays: 7,
    ),
    UnlockItem(
      id: 'focus.grain',
      title: 'Focus Grain Overlay (7d)',
      kind: UnlockItem.kindShop,
      costPoints: 10,
      rentalDays: 7,
    ),
    UnlockItem(
      id: 'badge.frame',
      title: 'Badge Frame (7d)',
      kind: UnlockItem.kindShop,
      costPoints: 10,
      rentalDays: 7,
    ),
  ];

  static final Map<String, UnlockItem> _byId = {
    for (final item in catalogue) item.id: item,
  };

  static UnlockItem? byId(String id) => _byId[id];

  /// Returns all unlock IDs currently active at [now] (permanent or unexpired).
  static Set<String> activeUnlocks(List<UnlockRecord> records, DateTime now) {
    final active = <String>{};
    for (final record in records) {
      if (record.isActiveAt(now)) {
        active.add(record.id.split('@').first);
      }
    }
    return Set<String>.unmodifiable(active);
  }

  /// Returns unspent points remaining from [totalPoints] after deducting all
  /// recorded unlock/rental costs, floored at `0`.
  static int pointsAvailable(int totalPoints, List<UnlockRecord> records) {
    final spent = records.fold<int>(0, (sum, r) => sum + r.costPoints);
    final available = totalPoints - spent;
    return available < 0 ? 0 : available;
  }
}
