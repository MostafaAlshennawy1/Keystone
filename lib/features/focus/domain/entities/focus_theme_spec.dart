import 'dart:ui' show Color, Shadow;

import 'package:equatable/equatable.dart';

/// Immutable visual specification for a focus screen theme.
class FocusThemeSpec extends Equatable {
  const FocusThemeSpec({
    required this.id,
    required this.displayName,
    required this.backgroundColor,
    required this.digitColor,
    required this.accentColor,
    required this.mutedColor,
    this.unlockId,
    this.digitShadows = const [],
    this.showPixelTomato = false,
    this.backgroundGradientEnd,
  });

  final String id;
  final String displayName;
  final Color backgroundColor;
  final Color digitColor;
  final Color accentColor;
  final Color mutedColor;
  final String? unlockId;
  final List<Shadow> digitShadows;
  final bool showPixelTomato;
  final Color? backgroundGradientEnd;

  bool get isFree => unlockId == null;

  @override
  List<Object?> get props => [
    id,
    displayName,
    backgroundColor,
    digitColor,
    accentColor,
    mutedColor,
    unlockId,
    digitShadows,
    showPixelTomato,
    backgroundGradientEnd,
  ];
}
