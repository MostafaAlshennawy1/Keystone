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
    pending: Color(0xFF5A564F),
    overdue: Color(0xFFB91C1C),
    lowPriority: Color(0xFF6E6A63),
    mediumPriority: Color(0xFF4A4742),
    highPriority: Color(0xFFB45309),
  );

  static const AppStatusColors dark = AppStatusColors(
    synced: Color(0xFF6EE7B7),
    pending: Color(0xFFC9C5BD),
    overdue: Color(0xFFF87171),
    lowPriority: Color(0xFF8E8C88),
    mediumPriority: Color(0xFFC9C5BD),
    highPriority: Color(0xFFFBBF24),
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

/// Material 3 Light & Dark theme definitions tuned for Keystone's monochrome
/// Carbon / Bone palette matching the logo.
abstract final class AppTheme {
  static const Color _seedColor = Color(0xFFF2EFE9);

  // Built once: ColorScheme.fromSeed generation is comparatively expensive
  // and was previously re-run on every MaterialApp build.
  static final ThemeData lightTheme = _buildTheme(Brightness.light);

  static final ThemeData darkTheme = _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final baseScheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: brightness,
    );
    final colorScheme = isDark
        ? baseScheme.copyWith(
            primary: const Color(0xFFF2EFE9),
            onPrimary: const Color(0xFF0D0D0E),
            surface: const Color(0xFF141416),
            onSurface: const Color(0xFFF2EFE9),
            onSurfaceVariant: const Color(0xFF8E8C88),
            outlineVariant: const Color(0xFF26262A),
            secondary: const Color(0xFFC9C5BD),
          )
        : baseScheme.copyWith(
            primary: const Color(0xFF171614),
            onPrimary: const Color(0xFFF6F3EE),
            surface: const Color(0xFFFFFFFF),
            onSurface: const Color(0xFF171614),
            onSurfaceVariant: const Color(0xFF6E6A63),
            outlineVariant: const Color(0xFFE2DDD3),
            secondary: const Color(0xFF5A564F),
          );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      extensions: [isDark ? AppStatusColors.dark : AppStatusColors.light],
      scaffoldBackgroundColor: isDark
          ? const Color(0xFF0D0D0E)
          : const Color(0xFFF6F3EE),
      dividerColor: isDark
          ? const Color(0xFF1E1E21)
          : const Color(0xFFE5E0D6),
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
        color: isDark ? const Color(0xFF141416) : const Color(0xFFFFFFFF),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: isDark ? const Color(0xFF222225) : const Color(0xFFE5E0D6),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          alignment: Alignment.center,
          minimumSize: const Size(0, 48),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            height: 1.15,
            leadingDistribution: TextLeadingDistribution.even,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          alignment: Alignment.center,
          minimumSize: const Size(0, 48),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            height: 1.15,
            leadingDistribution: TextLeadingDistribution.even,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          alignment: Alignment.center,
          minimumSize: const Size(0, 48),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            height: 1.15,
            leadingDistribution: TextLeadingDistribution.even,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          alignment: Alignment.center,
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            height: 1.15,
            leadingDistribution: TextLeadingDistribution.even,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF141416) : const Color(0xFFFFFFFF),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: isDark ? const Color(0xFF232326) : const Color(0xFFE2DDD3),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: isDark ? const Color(0xFF232326) : const Color(0xFFE2DDD3),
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
