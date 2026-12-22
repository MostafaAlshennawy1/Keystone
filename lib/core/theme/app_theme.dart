import 'package:flutter/material.dart';

/// Semantic status and priority colors registered as a [ThemeExtension].
@immutable
class AppStatusColors extends ThemeExtension<AppStatusColors> {
  const AppStatusColors({
    required this.synced,
    required this.pending,
    required this.overdue,
    required this.lowPriority,
    required this.mediumPriority,
    required this.highPriority,
  });

  final Color synced;
  final Color pending;
  final Color overdue;
  final Color lowPriority;
  final Color mediumPriority;
  final Color highPriority;

  static const AppStatusColors light = AppStatusColors(
    synced: Color(0xFF15803D),
    pending: Color(0xFFB45309),
    overdue: Color(0xFFDC2626),
    lowPriority: Color(0xFF0F766E),
    mediumPriority: Color(0xFFC2410C),
    highPriority: Color(0xFFB91C1C),
  );

  static const AppStatusColors dark = AppStatusColors(
    synced: Color(0xFF4ADE80),
    pending: Color(0xFFFBBF24),
    overdue: Color(0xFFF87171),
    lowPriority: Color(0xFF2DD4BF),
    mediumPriority: Color(0xFFFB923C),
    highPriority: Color(0xFFF87171),
  );

  @override
  AppStatusColors copyWith({
    Color? synced,
    Color? pending,
    Color? overdue,
    Color? lowPriority,
    Color? mediumPriority,
    Color? highPriority,
  }) {
    return AppStatusColors(
      synced: synced ?? this.synced,
      pending: pending ?? this.pending,
      overdue: overdue ?? this.overdue,
      lowPriority: lowPriority ?? this.lowPriority,
      mediumPriority: mediumPriority ?? this.mediumPriority,
      highPriority: highPriority ?? this.highPriority,
    );
  }

  @override
  AppStatusColors lerp(
    covariant ThemeExtension<AppStatusColors>? other,
    double t,
  ) {
    if (other is! AppStatusColors) return this;
    return AppStatusColors(
      synced: Color.lerp(synced, other.synced, t) ?? synced,
      pending: Color.lerp(pending, other.pending, t) ?? pending,
      overdue: Color.lerp(overdue, other.overdue, t) ?? overdue,
      lowPriority: Color.lerp(lowPriority, other.lowPriority, t) ?? lowPriority,
      mediumPriority:
          Color.lerp(mediumPriority, other.mediumPriority, t) ?? mediumPriority,
      highPriority:
          Color.lerp(highPriority, other.highPriority, t) ?? highPriority,
    );
  }
}

/// Convenient [BuildContext] accessor for [AppStatusColors].
extension AppStatusColorsX on BuildContext {
  AppStatusColors get statusColors {
    final theme = Theme.of(this);
    return theme.extension<AppStatusColors>() ??
        (theme.brightness == Brightness.dark
            ? AppStatusColors.dark
            : AppStatusColors.light);
  }
}

/// Material 3 Light & Dark theme definitions tuned for Liquid Glass surfaces.
abstract final class AppTheme {
  static const Color _seedColor = Color(0xFF2563EB);

  // Built once: ColorScheme.fromSeed generation is comparatively expensive
  // and was previously re-run on every MaterialApp build.
  static final ThemeData lightTheme = _buildTheme(Brightness.light);

  static final ThemeData darkTheme = _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: brightness,
    );

    final isDark = brightness == Brightness.dark;

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      extensions: [isDark ? AppStatusColors.dark : AppStatusColors.light],
      scaffoldBackgroundColor: isDark
          ? const Color(0xFF060A17)
          : const Color(0xFFEEF4FF),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: colorScheme.onSurface,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.white.withValues(alpha: 0.72),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.85),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.white.withValues(alpha: 0.72),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.55),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.55),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.error, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
      scrollbarTheme: ScrollbarThemeData(
        radius: const Radius.circular(999),
        thickness: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.hovered) ? 8 : 5,
        ),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          final base = isDark ? Colors.white : colorScheme.onSurfaceVariant;
          return base.withValues(
            alpha: states.contains(WidgetState.hovered) ? 0.42 : 0.22,
          );
        }),
      ),
    );
  }
}
