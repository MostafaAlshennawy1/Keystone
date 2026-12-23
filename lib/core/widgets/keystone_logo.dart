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

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? (size * 0.28);
    final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    final decodePx = (size * dpr).round();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF0D0D0E),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.14),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius - 1),
        child: Image.asset(
          assetPath,
          width: size,
          height: size,
          cacheWidth: decodePx,
          cacheHeight: decodePx,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }
}
