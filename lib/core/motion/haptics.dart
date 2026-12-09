import 'package:flutter/services.dart';

/// The five PostPurush haptic channels.
///
/// Enforces: the Haptics switch must be ON ([enabled], default off), at most
/// one haptic per [minGap] (50 ms), and never while a scroll is active
/// ([scrolling], updated by the root scroll listener in `app.dart`). Independent
/// of [MotionLevel]: Off still allows haptics when enabled.
abstract final class AppHaptics {
  /// Mirrors the user's `Haptics` switch.
  static bool enabled = false;

  /// True while any scrollable in the app is moving (flings included).
  static bool scrolling = false;

  static const Duration minGap = Duration(milliseconds: 50);

  /// Replaceable clock for tests.
  static DateTime Function() now = DateTime.now;
  static DateTime? _last;

  /// Clears throttle state (for tests).
  static void reset() => _last = null;

  static bool _allow() {
    if (!enabled || scrolling) return false;
    final DateTime t = now();
    final DateTime? l = _last;
    if (l != null && t.difference(l) < minGap) return false;
    _last = t;
    return true;
  }

  /// Selection changed: switch, chip, segmented toggle, nav destination, tab.
  static void tick() {
    if (_allow()) HapticFeedback.selectionClick();
  }

  /// Long-press trigger (at trigger time, not continuous hold).
  static void longPress() {
    if (_allow()) HapticFeedback.mediumImpact();
  }

  /// Drag crossed its commit point.
  static void threshold() {
    if (_allow()) HapticFeedback.mediumImpact();
  }

  /// Save or successful action.
  static void confirm() {
    if (_allow()) HapticFeedback.lightImpact();
  }

  /// Action rejected or failed.
  static void reject() {
    if (_allow()) HapticFeedback.heavyImpact();
  }
}
