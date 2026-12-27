import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show HapticFeedback;

/// Safe, web-guarded haptic feedback helpers for Keystone interactions.
abstract final class KeystoneHaptics {
  static Future<void> light() async {
    if (kIsWeb) return;
    try {
      await HapticFeedback.lightImpact();
    } catch (_) {}
  }

  static Future<void> medium() async {
    if (kIsWeb) return;
    try {
      await HapticFeedback.mediumImpact();
    } catch (_) {}
  }

  static Future<void> success() async {
    if (kIsWeb) return;
    try {
      await HapticFeedback.mediumImpact();
      await HapticFeedback.selectionClick();
    } catch (_) {}
  }

  static Future<void> warning() async {
    if (kIsWeb) return;
    try {
      await HapticFeedback.heavyImpact();
    } catch (_) {}
  }
}
