import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'haptics.dart';

/// How much PostPurush moves. Chosen automatically from hardware tier and OS
/// accessibility flags (never exposed as a manual Motion toggle).
enum MotionLevel { expressive, subtle, off }

/// Cached RAM probe result. [unknown] treats the device as [normal] until the
/// platform call completes after launch.
enum DeviceClass { unknown, normal, low }

/// When the morphing floating header pill appears on scroll, or [off] when the
/// header scrolls away with the page.
enum FloatingHeaderMode { always, scrollUp, scrollStop, off }

/// Total RAM under this threshold (MB) classifies a phone as low-end (`Subtle`
/// motion tier). Android reports ~3.6 GB on 4 GB phones and ~2.8 GB on 3 GB
/// phones, so the cut sits at 3584 MB.
const int kLowRamMb = 3584;

DeviceClass classifyDevice({required int? ramMb, bool lowRamFlag = false}) =>
    lowRamFlag || (ramMb != null && ramMb < kLowRamMb)
    ? DeviceClass.low
    : DeviceClass.normal;

MotionLevel resolveMotionLevel(
  DeviceClass device, {
  bool systemOff = false,
}) {
  if (systemOff) return MotionLevel.off;
  return device == DeviceClass.low
      ? MotionLevel.subtle
      : MotionLevel.expressive;
}

/// Boot-time motion/header state read synchronously from `SharedPreferences` in
/// `main()`.
@immutable
class MotionBoot {
  const MotionBoot({
    this.device = DeviceClass.unknown,
    this.haptics = false,
    this.floatingHeader = FloatingHeaderMode.always,
    this.lastPillMode = FloatingHeaderMode.always,
  });

  factory MotionBoot.fromPrefs(SharedPreferences p) {
    final int devIdx = (p.getInt(kDeviceClassKey) ?? 0).clamp(
      0,
      DeviceClass.values.length - 1,
    );
    final int modeIdx = (p.getInt(kFloatingHeaderKey) ?? 0).clamp(
      0,
      FloatingHeaderMode.values.length - 1,
    );
    final int lastIdx = (p.getInt(kLastPillModeKey) ?? 0).clamp(
      0,
      FloatingHeaderMode.scrollStop.index,
    );
    return MotionBoot(
      device: DeviceClass.values[devIdx],
      haptics: p.getBool(kHapticsKey) ?? false,
      floatingHeader: FloatingHeaderMode.values[modeIdx],
      lastPillMode: FloatingHeaderMode.values[lastIdx],
    );
  }

  static const String kDeviceClassKey = 'motion.deviceClass';
  static const String kHapticsKey = 'haptics.enabled';
  static const String kFloatingHeaderKey = 'header.floatingMode';
  static const String kLastPillModeKey = 'header.lastPillMode';

  final DeviceClass device;
  final bool haptics;
  final FloatingHeaderMode floatingHeader;
  final FloatingHeaderMode lastPillMode;
}

final Provider<MotionBoot> bootMotionProvider = Provider<MotionBoot>(
  (Ref ref) => const MotionBoot(),
);

/// Device RAM tier, probed once per install off the startup path and cached.
class MotionDeviceNotifier extends Notifier<DeviceClass> {
  @override
  DeviceClass build() => ref.watch(bootMotionProvider).device;

  /// Calls [probe] once when [state] is still [DeviceClass.unknown] (or when
  /// [force] is true, e.g., tests).
  Future<void> check(
    Future<(int, bool)?> Function() probe, {
    bool force = false,
  }) async {
    if (!force && state != DeviceClass.unknown) return;
    try {
      final (int, bool)? result = await probe();
      final DeviceClass c = result == null
          ? DeviceClass.normal
          : classifyDevice(ramMb: result.$1, lowRamFlag: result.$2);
      state = c;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setInt(MotionBoot.kDeviceClassKey, c.index);
    } catch (e) {
      debugPrint('PostPurush: device memory probe failed: $e');
    }
  }
}

final NotifierProvider<MotionDeviceNotifier, DeviceClass> motionDeviceProvider =
    NotifierProvider<MotionDeviceNotifier, DeviceClass>(
      MotionDeviceNotifier.new,
    );

/// Effective device-derived motion level (OS accessibility applied in [MotionScopeHost]).
final Provider<MotionLevel> motionLevelProvider = Provider<MotionLevel>(
  (Ref ref) => resolveMotionLevel(ref.watch(motionDeviceProvider)),
);

/// Inherited effective [MotionLevel] for the subtree.
class MotionScope extends InheritedWidget {
  const MotionScope({
    required this.level,
    required this.systemOff,
    required super.child,
    super.key,
  });

  final MotionLevel level;
  final bool systemOff;

  static MotionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MotionScope>();

  @override
  bool updateShouldNotify(MotionScope oldWidget) =>
      oldWidget.level != level || oldWidget.systemOff != systemOff;
}

/// Bridges [motionLevelProvider] and OS `disableAnimations` / `accessibleNavigation`.
class MotionScopeHost extends ConsumerWidget {
  const MotionScopeHost({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool systemOff =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        (MediaQuery.maybeAccessibleNavigationOf(context) ?? false);
    final MotionLevel level = ref.watch(motionLevelProvider);
    return MotionScope(
      level: systemOff ? MotionLevel.off : level,
      systemOff: systemOff,
      child: child,
    );
  }
}

/// Haptics setting (`Settings -> Look -> Haptics`), synced with [AppHaptics.enabled].
class HapticsEnabledNotifier extends Notifier<bool> {
  @override
  bool build() {
    final bool enabled = ref.watch(bootMotionProvider).haptics;
    AppHaptics.enabled = enabled;
    return enabled;
  }

  Future<void> set(bool value) async {
    state = value;
    AppHaptics.enabled = value;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(MotionBoot.kHapticsKey, value);
    } catch (e) {
      debugPrint('PostPurush: failed saving haptics toggle: $e');
    }
  }
}

final NotifierProvider<HapticsEnabledNotifier, bool> hapticsEnabledProvider =
    NotifierProvider<HapticsEnabledNotifier, bool>(HapticsEnabledNotifier.new);

/// Floating header pill setting (`Always`, `When scrolling up`, `When scrolling stops`, `Off`).
class FloatingHeaderNotifier extends Notifier<FloatingHeaderMode> {
  @override
  FloatingHeaderMode build() => ref.watch(bootMotionProvider).floatingHeader;

  Future<void> set(FloatingHeaderMode mode) async {
    state = mode;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setInt(MotionBoot.kFloatingHeaderKey, mode.index);
      if (mode != FloatingHeaderMode.off) {
        await prefs.setInt(MotionBoot.kLastPillModeKey, mode.index);
      }
    } catch (e) {
      debugPrint('PostPurush: failed saving floating header mode: $e');
    }
  }
}

final NotifierProvider<FloatingHeaderNotifier, FloatingHeaderMode>
floatingHeaderProvider =
    NotifierProvider<FloatingHeaderNotifier, FloatingHeaderMode>(
      FloatingHeaderNotifier.new,
    );
