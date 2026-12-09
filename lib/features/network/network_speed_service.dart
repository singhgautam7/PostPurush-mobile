import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/util/platform_surfaces.dart';
import '../../features/settings/settings_controller.dart';

@immutable
class SpeedTestResult {
  const SpeedTestResult({
    required this.downloadMbps,
    required this.uploadMbps,
    required this.latencyMs,
    required this.jitterMs,
    required this.measuredAt,
  });

  factory SpeedTestResult.fromJson(Map<String, Object?> json) =>
      SpeedTestResult(
        downloadMbps: (json['downloadMbps'] as num?)?.toDouble() ?? 0,
        uploadMbps: (json['uploadMbps'] as num?)?.toDouble() ?? 0,
        latencyMs: (json['latencyMs'] as num?)?.toInt() ?? 0,
        jitterMs: (json['jitterMs'] as num?)?.toInt() ?? 0,
        measuredAt:
            DateTime.tryParse(json['measuredAt'] as String? ?? '') ??
            DateTime.now(),
      );

  final double downloadMbps;
  final double uploadMbps;
  final int latencyMs;
  final int jitterMs;
  final DateTime measuredAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'downloadMbps': downloadMbps,
    'uploadMbps': uploadMbps,
    'latencyMs': latencyMs,
    'jitterMs': jitterMs,
    'measuredAt': measuredAt.toIso8601String(),
  };

  static const String kPrefKey = 'speed.lastResult';
}

@immutable
class HostDiagnosticResult {
  const HostDiagnosticResult({
    required this.host,
    required this.port,
    required this.addresses,
    this.dnsMs,
    this.tcpMs,
    this.tlsMs,
    this.certSubject,
    this.certIssuer,
    this.certValidUntil,
    this.error,
  });

  final String host;
  final int port;
  final List<String> addresses;
  final int? dnsMs;
  final int? tcpMs;
  final int? tlsMs;
  final String? certSubject;
  final String? certIssuer;
  final DateTime? certValidUntil;
  final String? error;
}

@immutable
class DeviceNetworkSnapshot {
  const DeviceNetworkSnapshot({
    this.connected = false,
    this.validated = false,
    this.metered = false,
    this.transports = const <String>[],
    this.interfaceName,
    this.dnsServers = const <String>[],
    this.localIps = const <String>[],
    this.mtu,
    this.downstreamKbps,
    this.upstreamKbps,
  });

  final bool connected;
  final bool validated;
  final bool metered;
  final List<String> transports;
  final String? interfaceName;
  final List<String> dnsServers;
  final List<String> localIps;
  final int? mtu;
  final int? downstreamKbps;
  final int? upstreamKbps;
}

/// Persists only the last user-triggered speed test summary so the Home widget
/// can show recent performance without running background probes.
class LastSpeedResultNotifier extends Notifier<SpeedTestResult?> {
  @override
  SpeedTestResult? build() {
    final SharedPreferences prefs = ref.watch(prefsProvider);
    final String? raw = prefs.getString(SpeedTestResult.kPrefKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, Object?>) {
        return SpeedTestResult.fromJson(decoded);
      }
      if (decoded is Map) {
        return SpeedTestResult.fromJson(decoded.cast<String, Object?>());
      }
    } catch (_) {}
    return null;
  }

  Future<void> save(SpeedTestResult result) async {
    state = result;
    final SharedPreferences prefs = ref.read(prefsProvider);
    await prefs.setString(
      SpeedTestResult.kPrefKey,
      jsonEncode(result.toJson()),
    );
  }
}

final NotifierProvider<LastSpeedResultNotifier, SpeedTestResult?>
lastSpeedResultProvider =
    NotifierProvider<LastSpeedResultNotifier, SpeedTestResult?>(
      LastSpeedResultNotifier.new,
    );

/// Reads Android `ConnectivityManager` state + `dart:io` interfaces locally
/// with zero outbound network traffic.
Future<DeviceNetworkSnapshot> readDeviceNetworkSnapshot() async {
  final Map<String, Object?> plat = await PlatformSurfaces.networkInfo();
  final List<String> ips = <String>[];
  try {
    final List<NetworkInterface> ifaces = await NetworkInterface.list(
      includeLoopback: false,
    );
    for (final NetworkInterface iface in ifaces) {
      for (final InternetAddress addr in iface.addresses) {
        ips.add('${iface.name}: ${addr.address}');
      }
    }
  } catch (_) {}

  final List<String> transports = <String>[
    if (plat['transports'] is List)
      for (final Object? t in plat['transports']! as List<Object?>)
        if (t != null) '$t',
  ];
  final List<String> dns = <String>[
    if (plat['dnsServers'] is List)
      for (final Object? d in plat['dnsServers']! as List<Object?>)
        if (d != null) '$d',
  ];

  return DeviceNetworkSnapshot(
    connected: plat['connected'] == true || ips.isNotEmpty,
    validated: plat['validated'] == true,
    metered: plat['metered'] == true,
    transports: transports,
    interfaceName: plat['interfaceName'] as String?,
    dnsServers: dns,
    localIps: ips,
    mtu: (plat['mtu'] as num?)?.toInt(),
    downstreamKbps: (plat['downstreamKbps'] as num?)?.toInt(),
    upstreamKbps: (plat['upstreamKbps'] as num?)?.toInt(),
  );
}

final FutureProvider<DeviceNetworkSnapshot> deviceNetworkSnapshotProvider =
    FutureProvider<DeviceNetworkSnapshot>((Ref ref) async {
      return readDeviceNetworkSnapshot();
    });

/// Runs an explicit, user-initiated throughput & latency measurement using
/// Cloudflare's public speed probe (`speed.cloudflare.com`).
Future<SpeedTestResult> runManualSpeedTest({
  required Dio dio,
  required int downloadBytes,
  CancelToken? cancelToken,
  void Function(String stage, double progress)? onStage,
}) async {
  const String pingUrl = 'https://speed.cloudflare.com/__down?bytes=0';
  final List<int> rtts = <int>[];
  for (int i = 0; i < 4; i++) {
    onStage?.call('Latency (${i + 1}/4)', (i + 1) * 0.08);
    final Stopwatch sw = Stopwatch()..start();
    await dio.get<List<int>>(
      pingUrl,
      cancelToken: cancelToken,
      options: Options(responseType: ResponseType.bytes),
    );
    sw.stop();
    rtts.add(sw.elapsedMilliseconds);
  }
  rtts.sort();
  final int medianPing = rtts[rtts.length ~/ 2];
  int jitter = 0;
  if (rtts.length > 1) {
    int sumDiff = 0;
    for (int i = 1; i < rtts.length; i++) {
      sumDiff += (rtts[i] - rtts[i - 1]).abs();
    }
    jitter = (sumDiff / (rtts.length - 1)).round();
  }

  onStage?.call('Download test', 0.35);
  final Stopwatch dlSw = Stopwatch()..start();
  final Response<List<int>> dlResp = await dio.get<List<int>>(
    'https://speed.cloudflare.com/__down?bytes=$downloadBytes',
    cancelToken: cancelToken,
    options: Options(responseType: ResponseType.bytes),
    onReceiveProgress: (int received, int total) {
      final int denom = total > 0 ? total : downloadBytes;
      onStage?.call(
        'Downloading',
        0.35 + 0.40 * (received / denom).clamp(0.0, 1.0),
      );
    },
  );
  dlSw.stop();
  final int receivedBytes = dlResp.data?.length ?? downloadBytes;
  final double dlSec = (dlSw.elapsedMicroseconds / 1000000.0).clamp(
    0.005,
    120.0,
  );
  final double downloadMbps = (receivedBytes * 8.0) / (dlSec * 1000000.0);

  onStage?.call('Upload test', 0.80);
  final int upBytes = (downloadBytes ~/ 4).clamp(65536, 524288);
  final Uint8List payload = Uint8List(upBytes);
  final Stopwatch ulSw = Stopwatch()..start();
  await dio.post<Object?>(
    'https://speed.cloudflare.com/__up',
    data: Stream<List<int>>.value(<int>[...payload]),
    cancelToken: cancelToken,
    options: Options(
      headers: <String, Object?>{
        Headers.contentLengthHeader: upBytes,
        Headers.contentTypeHeader: 'application/octet-stream',
      },
      responseType: ResponseType.plain,
    ),
    onSendProgress: (int sent, int total) {
      final int denom = total > 0 ? total : upBytes;
      onStage?.call(
        'Uploading',
        0.80 + 0.20 * (sent / denom).clamp(0.0, 1.0),
      );
    },
  );
  ulSw.stop();
  final double ulSec = (ulSw.elapsedMicroseconds / 1000000.0).clamp(
    0.005,
    120.0,
  );
  final double uploadMbps = (upBytes * 8.0) / (ulSec * 1000000.0);

  return SpeedTestResult(
    downloadMbps: downloadMbps,
    uploadMbps: uploadMbps,
    latencyMs: medianPing,
    jitterMs: jitter,
    measuredAt: DateTime.now(),
  );
}

/// Runs explicit DNS, TCP handshake, and TLS certificate inspection on [rawTarget].
Future<HostDiagnosticResult> inspectHostDiagnostics(String rawTarget) async {
  String host = rawTarget.trim();
  int port = 443;
  if (host.contains('://')) {
    final Uri? u = Uri.tryParse(host);
    if (u != null && u.host.isNotEmpty) {
      host = u.host;
      port = u.hasPort ? u.port : (u.scheme == 'http' ? 80 : 443);
    }
  } else if (host.contains(':')) {
    final List<String> parts = host.split(':');
    host = parts.first.trim();
    port = int.tryParse(parts.last.trim()) ?? 443;
  }
  if (host.isEmpty) {
    return const HostDiagnosticResult(
      host: '',
      port: 443,
      addresses: <String>[],
      error: 'Enter a domain or URL to inspect.',
    );
  }

  try {
    final Stopwatch dnsSw = Stopwatch()..start();
    final List<InternetAddress> addrs = await InternetAddress.lookup(
      host,
    ).timeout(const Duration(seconds: 6));
    dnsSw.stop();
    final List<String> addrStrings = <String>[
      for (final InternetAddress a in addrs) a.address,
    ];

    final Stopwatch tcpSw = Stopwatch()..start();
    final Socket rawSock = await Socket.connect(
      host,
      port,
      timeout: const Duration(seconds: 6),
    );
    tcpSw.stop();
    await rawSock.close();

    int? tlsMs;
    String? subject;
    String? issuer;
    DateTime? validUntil;
    if (port != 80) {
      final Stopwatch tlsSw = Stopwatch()..start();
      final SecureSocket tlsSock = await SecureSocket.connect(
        host,
        port,
        timeout: const Duration(seconds: 6),
        onBadCertificate: (_) => true,
      );
      tlsSw.stop();
      tlsMs = tlsSw.elapsedMilliseconds;
      final X509Certificate? cert = tlsSock.peerCertificate;
      if (cert != null) {
        subject = cert.subject;
        issuer = cert.issuer;
        validUntil = cert.endValidity;
      }
      await tlsSock.close();
    }

    return HostDiagnosticResult(
      host: host,
      port: port,
      addresses: addrStrings,
      dnsMs: dnsSw.elapsedMilliseconds,
      tcpMs: tcpSw.elapsedMilliseconds,
      tlsMs: tlsMs,
      certSubject: subject,
      certIssuer: issuer,
      certValidUntil: validUntil,
    );
  } catch (e) {
    return HostDiagnosticResult(
      host: host,
      port: port,
      addresses: const <String>[],
      error: '$e',
    );
  }
}
