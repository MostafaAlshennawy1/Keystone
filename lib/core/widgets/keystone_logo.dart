import 'package:flutter/material.dart';

/// Displays the official Keystone brand mark (bow, keystone grip, loosed arrow).
///
/// Decodes the asset at its display pixel size via [cacheWidth]/[cacheHeight]
/// to avoid holding a full 1024×1024 texture in memory for small UI icons.
class KeystoneLogo extends StatelessWidget {
  const KeystoneLogo({
    super.key,
    this.size = 64,
    this.borderRadius,
  });

  final double size;
  final double? borderRadius;

  static const String assetPath = 'assets/identity/icon-1024.png';

  static const ColorFilter _invertColors = ColorFilter.matrix(<double>[
    -1, 0, 0, 0, 255,
    0, -1, 0, 0, 255,
    0, 0, -1, 0, 255,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = borderRadius ?? (size * 0.28);
    final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    final decodePx = (size * dpr).round();

    final image = Image.asset(
      assetPath,
      width: size,
      height: size,
      cacheWidth: decodePx,
      cacheHeight: decodePx,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
    );

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0D0D0E) : Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.black.withValues(alpha: 0.10),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius - 1),
        child: isDark
            ? image
            : ColorFiltered(
                colorFilter: _invertColors,
                child: image,
              ),
      ),
    );
  }
}
