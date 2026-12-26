import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Centralized haptic feedback helper for primary navigation and actions.
///
/// Safe across platforms (no-op on web and when [enabled] is `false`).
class AppHaptics {
  AppHaptics._();

  /// Global toggle allowing tests or user settings to disable haptics.
  static bool enabled = true;

  /// Subtle tick for tab, rail, and segmented-control selection changes.
  static Future<void> selection() async {
    if (!enabled || kIsWeb) return;
    await HapticFeedback.selectionClick();
  }

  /// Light impact for secondary taps and floating action triggers.
  static Future<void> lightImpact() async {
    if (!enabled || kIsWeb) return;
    await HapticFeedback.lightImpact();
  }

  /// Medium impact for high-signal confirmations.
  static Future<void> mediumImpact() async {
    if (!enabled || kIsWeb) return;
    await HapticFeedback.mediumImpact();
  }
}
