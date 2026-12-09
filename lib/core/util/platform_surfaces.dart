import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reads platform facts over `com.grs.postpurush/platform` (`MainActivity.kt`).
abstract final class PlatformSurfaces {
  static const MethodChannel _channel = MethodChannel(
    'com.grs.postpurush/platform',
  );

  static (int, bool)? _cachedMemory;
  static int? _cachedSdkInt;

  /// The installed version, or null off-device / in widget tests.
  static Future<AppVersion?> appVersion() async {
    try {
      final Map<Object?, Object?>? raw = await _channel
          .invokeMapMethod<Object?, Object?>('appVersion');
      if (raw == null) return null;
      final String name = raw['name'] as String? ?? '';
      if (name.isEmpty) return null;
      return AppVersion(name: name, code: (raw['code'] as num?)?.toInt() ?? 0);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Physical RAM in MB and `ActivityManager.isLowRamDevice` for motion tier
  /// classification. Returns null off Android or in widget tests.
  static Future<(int, bool)?> deviceMemory() async {
    if (_cachedMemory != null) return _cachedMemory;
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final Map<Object?, Object?>? raw = await _channel
          .invokeMapMethod<Object?, Object?>('deviceMemory');
      if (raw == null) return null;
      final int? totalMb = (raw['totalMb'] as num?)?.toInt();
      final bool lowRam = raw['lowRam'] == true;
      if (totalMb == null) return null;
      return _cachedMemory = (totalMb, lowRam);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Android SDK API level, or null on non-Android / test harnesses.
  static Future<int?> sdkInt() async {
    if (_cachedSdkInt != null) return _cachedSdkInt;
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final int? sdk = await _channel.invokeMethod<int>('sdkInt');
      return _cachedSdkInt = sdk;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Pushes the saved theme mode into Android 13+ splash preferences so the
  /// next cold start matches immediately.
  static Future<void> syncSplashTheme() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<bool>('syncSplashTheme');
    } on PlatformException {
      // Non-fatal.
    } on MissingPluginException {
      // Tests.
    }
  }

  /// Reads the active Android network transport, metered state, link
  /// bandwidth estimates, DNS servers, and MTU. Empty on non-Android or tests.
  static Future<Map<String, Object?>> networkInfo() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return const <String, Object?>{};
    }
    try {
      final Map<Object?, Object?>? raw = await _channel
          .invokeMapMethod<Object?, Object?>('networkInfo');
      if (raw == null) return const <String, Object?>{};
      return <String, Object?>{
        for (final MapEntry<Object?, Object?> e in raw.entries)
          if (e.key != null) e.key.toString(): e.value,
      };
    } on PlatformException {
      return const <String, Object?>{};
    } on MissingPluginException {
      return const <String, Object?>{};
    }
  }
}

class AppVersion {
  const AppVersion({required this.name, required this.code});

  final String name;
  final int code;

  @override
  String toString() => 'v$name · build $code';
}

/// Read once per launch: the package cannot change while the app is running.
final FutureProvider<AppVersion?> appVersionProvider =
    FutureProvider<AppVersion?>((Ref ref) => PlatformSurfaces.appVersion());
