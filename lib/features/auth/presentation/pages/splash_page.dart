import 'package:flutter/material.dart';

import '../../../../core/theme/liquid_glass.dart';
import '../../../../core/widgets/keystone_logo.dart';

/// Branded Liquid Glass splash screen shown while resolving persisted
/// authentication state.
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return LiquidGlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: GlassContainer(
              borderRadius: 28,
              blurSigma: 18,
              padding: const EdgeInsets.symmetric(
                horizontal: 36,
                vertical: 34,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const KeystoneLogo(size: 84, borderRadius: 24),
                  const SizedBox(height: 22),
                  Text(
                    'Keystone',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Offline-first tasks, always in sync',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
