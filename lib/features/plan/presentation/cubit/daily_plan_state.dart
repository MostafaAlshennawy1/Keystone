import 'package:equatable/equatable.dart';

import '../../domain/plan_generator.dart';

sealed class DailyPlanState extends Equatable {
  const DailyPlanState();

  @override
  List<Object?> get props => [];
}

final class DailyPlanInitial extends DailyPlanState {
  const DailyPlanInitial();
}

final class DailyPlanLoading extends DailyPlanState {
  const DailyPlanLoading();
}

final class DailyPlanLoaded extends DailyPlanState {
  const DailyPlanLoaded({
    required this.day,
    required this.slots,
    required this.carriedOverCount,
    this.errorMessage,
  });

  final String day;
  final List<PlanSlotItem> slots;
  final int carriedOverCount;
  final String? errorMessage;

  PlanSlotItem? slotAt(int slotIndex) {
    for (final slot in slots) {
      if (slot.slotIndex == slotIndex) return slot;
    }
    return null;
  }

  DailyPlanLoaded copyWith({
    String? day,
    List<PlanSlotItem>? slots,
    int? carriedOverCount,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return DailyPlanLoaded(
      day: day ?? this.day,
      slots: slots ?? this.slots,
      carriedOverCount: carriedOverCount ?? this.carriedOverCount,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [day, slots, carriedOverCount, errorMessage];
}

final class DailyPlanError extends DailyPlanState {
  const DailyPlanError(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}
