import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/time/clock.dart';
import '../../../progress/data/daily_stats_calculator.dart';
import '../../data/unlocks_repository.dart';
import '../../domain/unlock_evaluator.dart';
import '../pages/unlocks_page.dart';
import 'unlocks_state.dart';

/// Manages the unlocks shop balance, rating-earned tier rewards, timed rentals,
/// and permanent ownership upgrades backed by [UnlocksRepository] and
/// [DailyStatsCalculator].
class UnlocksCubit extends Cubit<UnlocksState> {
  UnlocksCubit({
    required UnlocksRepository unlocksRepository,
    required DailyStatsCalculator statsCalculator,
    required Clock clock,
    void Function()? onLocalMutation,
  }) : _unlocksRepository = unlocksRepository,
       _statsCalculator = statsCalculator,
       _clock = clock,
       _onLocalMutation = onLocalMutation,
       super(const UnlocksInitial());

  final UnlocksRepository _unlocksRepository;
  final DailyStatsCalculator _statsCalculator;
  final Clock _clock;
  void Function()? _onLocalMutation;
  bool _purchaseInFlight = false;

  /// Sets or clears the callback invoked after local unlock mutations.
  void setOnLocalMutation(void Function()? cb) {
    _onLocalMutation = cb;
  }

  /// Normalizes timed rental theme IDs into base theme IDs so focus screens
  /// and theme registries unlock rented themes seamlessly.
  static Set<String> normalizeFocusUnlockIds(Set<String> rawIds) {
    final normalized = <String>{...rawIds};
    if (normalized.contains('theme.rental.norse')) {
      normalized.add('theme.norse');
    }
    if (normalized.contains('theme.rental.eighties')) {
      normalized.add('theme.eighties');
    }
    if (normalized.contains('theme.rental.arcade')) {
      normalized.add('theme.arcade');
    }
    if (normalized.contains('theme.rental.dune')) {
      normalized.add('theme.dune');
    }
    if (normalized.contains('theme.rental.candle')) {
      normalized.add('theme.candle');
    }
    return Set<String>.unmodifiable(normalized);
  }

  /// Rebuilds daily progress stats, reads persisted unlock records, and emits
  /// the computed [UnlocksLoaded] snapshot.
  Future<void> load({String? feedbackMessage}) async {
    emit(const UnlocksLoading());
    await _reload(feedbackMessage: feedbackMessage);
  }

  /// Purchases a timed rental for [item] if [UnlocksLoaded.availablePoints]
  /// covers [UnlockItem.costPoints].
  Future<bool> rentItem(UnlockItem item) async {
    if (_purchaseInFlight) return false;
    _purchaseInFlight = true;
    try {
      final current = await _ensureLoaded();
      if (current == null) return false;
      if (current.permanentlyOwnedIds.contains(item.id)) return false;

      if (current.availablePoints < item.costPoints) {
        emit(
          current.copyWith(
            feedbackMessage: 'Not enough points to rent ${item.title}.',
          ),
        );
        return false;
      }

      final now = _clock.now().toUtc();
      final existingRecords = await _unlocksRepository.getRecords();
      final hasExistingRow = existingRecords.any((r) => r.id == item.id);
      final recordId = hasExistingRow
          ? '${item.id}@${now.microsecondsSinceEpoch}'
          : item.id;
      final record = UnlockRecord(
        id: recordId,
        kind: UnlockItem.kindShop,
        costPoints: item.costPoints,
        unlockedAt: now,
        expiresAt: now.add(Duration(days: item.rentalDays ?? 7)),
      );

      await _unlocksRepository.grantUnlock(record);
      await _reload(feedbackMessage: 'Rented ${item.title}.');
      _onLocalMutation?.call();
      return true;
    } finally {
      _purchaseInFlight = false;
    }
  }

  /// Permanently unlocks [item] using [UnlocksPage.defaultOwnCost].
  ///
  /// Because the `unlocks` table uses `id TEXT PRIMARY KEY`, owning a
  /// previously rented item replaces that row with `expiresAt: null` and
  /// `costPoints: ownCost` via LWW upsert.
  Future<bool> ownItem(UnlockItem item) async {
    if (_purchaseInFlight) return false;
    _purchaseInFlight = true;
    try {
      final current = await _ensureLoaded();
      if (current == null) return false;
      if (current.permanentlyOwnedIds.contains(item.id)) return false;

      final ownCost = UnlocksPage.defaultOwnCost(item);
      if (current.availablePoints < ownCost) {
        emit(
          current.copyWith(
            feedbackMessage: 'Not enough points to own ${item.title}.',
          ),
        );
        return false;
      }

      final now = _clock.now().toUtc();
      final existingRecords = await _unlocksRepository.getRecords();
      final hasBaseRow = existingRecords.any((r) => r.id == item.id);
      // Item 16: preserve prior rental charge rows instead of overwriting them
      // with the Own purchase (which would silently refund the rental).
      final recordId = hasBaseRow
          ? '${item.id}@${now.microsecondsSinceEpoch}'
          : item.id;
      final record = UnlockRecord(
        id: recordId,
        kind: UnlockItem.kindShop,
        costPoints: ownCost,
        unlockedAt: now,
        expiresAt: null,
      );

      await _unlocksRepository.grantUnlock(record);
      await _reload(feedbackMessage: 'Owned ${item.title}.');
      _onLocalMutation?.call();
      return true;
    } finally {
      _purchaseInFlight = false;
    }
  }

  /// True when the latest score rebuild was skipped due to an incomplete pull.
  bool get isWaitingForFullSync => _statsCalculator.isWaitingForFullSync;

  /// Clears any transient [UnlocksLoaded.feedbackMessage].
  void clearFeedback() {
    final current = state;
    if (current is UnlocksLoaded && current.feedbackMessage != null) {
      emit(current.copyWith(clearFeedback: true));
    }
  }

  /// Resets the unlocks state back to [UnlocksInitial].
  void reset() {
    if (!isClosed) {
      emit(const UnlocksInitial());
    }
  }

  Future<UnlocksLoaded?> _ensureLoaded() async {
    final current = state;
    if (current is UnlocksLoaded) return current;
    await load();
    final next = state;
    return next is UnlocksLoaded ? next : null;
  }

  Future<void> _reload({String? feedbackMessage}) async {
    try {
      final summary = await _statsCalculator.rebuildAll();
      final records = await _unlocksRepository.getRecords();
      final now = _clock.now().toUtc();

      final lifetimePoints = summary.totalPoints;
      final spentPoints = records.fold<int>(
        0,
        (sum, record) => sum + record.costPoints,
      );
      final availablePoints = math.max(0, lifetimePoints - spentPoints);

      final rawActiveIds = <String>{};
      final permanentlyOwnedIds = <String>{};
      final rentalExpiries = <String, DateTime>{};
      final existingIds = <String>{for (final record in records) record.id};

      var persistedNewTier = false;
      for (final item in UnlockEvaluator.catalogue) {
        if (item.kind == UnlockItem.kindTier &&
            item.requiredRating != null &&
            summary.currentRating >= item.requiredRating!) {
          rawActiveIds.add(item.id);
          if (!existingIds.contains(item.id)) {
            await _unlocksRepository.grantUnlock(
              UnlockRecord(
                id: item.id,
                kind: UnlockItem.kindTier,
                costPoints: 0,
                unlockedAt: now,
                expiresAt: null,
              ),
            );
            existingIds.add(item.id);
            persistedNewTier = true;
          }
        }
      }
      if (persistedNewTier) {
        _onLocalMutation?.call();
      }

      for (final record in records) {
        final baseId = record.id.split('@').first;
        if (record.expiresAt == null) {
          rawActiveIds.add(baseId);
          if (record.kind != UnlockItem.kindTier) {
            permanentlyOwnedIds.add(baseId);
          }
        } else if (record.isActiveAt(now)) {
          rawActiveIds.add(baseId);
          final expiry = record.expiresAt!.toUtc();
          final existing = rentalExpiries[baseId];
          if (existing == null || expiry.isAfter(existing)) {
            rentalExpiries[baseId] = expiry;
          }
        }
      }
      // Once permanently owned, never surface a stale rental expiry badge.
      rentalExpiries.removeWhere((id, _) => permanentlyOwnedIds.contains(id));

      emit(
        UnlocksLoaded(
          summary: summary,
          lifetimePoints: lifetimePoints,
          spentPoints: spentPoints,
          availablePoints: availablePoints,
          activeUnlockIds: normalizeFocusUnlockIds(rawActiveIds),
          permanentlyOwnedIds: Set<String>.unmodifiable(permanentlyOwnedIds),
          rentalExpiries: Map<String, DateTime>.unmodifiable(rentalExpiries),
          feedbackMessage: feedbackMessage,
        ),
      );
    } catch (error) {
      emit(UnlocksError(error.toString()));
    }
  }
}
