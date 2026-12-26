import 'package:flutter/material.dart';

import '../../../../core/widgets/keystone_logo.dart';

/// Minimal monochrome splash screen matching the Web inline HTML splash
/// pixel-for-pixel so cold startup feels like one seamless splash with zero
/// double-splash jump or theme flash.
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0D0D0E) : const Color(0xFFF6F3EE);
    final fg = isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);

    return Scaffold(
      backgroundColor: bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const KeystoneLogo(size: 72, borderRadius: 18),
            const SizedBox(height: 18),
            Text(
              'Keystone',
              style: theme.textTheme.titleLarge?.copyWith(
                color: fg,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
