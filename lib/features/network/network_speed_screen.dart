import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/util/format.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/chips.dart';
import '../../core/widgets/fields.dart';
import '../../core/widgets/section_header.dart';
import '../settings/settings_controller.dart';
import 'network_speed_service.dart';

enum NetworkSpeedTab { speed, config }

/// Merged Speed Test & Network Configuration / Diagnostics screen, opened from
/// both the Home widget and the More tab.
class NetworkSpeedScreen extends ConsumerStatefulWidget {
  const NetworkSpeedScreen({
    this.initialTab = NetworkSpeedTab.speed,
    super.key,
  });

  final NetworkSpeedTab initialTab;

  @override
  ConsumerState<NetworkSpeedScreen> createState() => _NetworkSpeedScreenState();
}

class _NetworkSpeedScreenState extends ConsumerState<NetworkSpeedScreen> {
  late NetworkSpeedTab _tab = widget.initialTab;

  // Speed test state
  int _payloadBytes = 1024 * 1024;
  bool _runningSpeed = false;
  String _stage = '';
  double _progress = 0;
  CancelToken? _cancelToken;
  String? _speedError;

  // DNS / TLS inspector state
  final TextEditingController _hostCtrl = TextEditingController(
    text: 'postman-echo.com',
  );
  bool _inspectingHost = false;
  HostDiagnosticResult? _hostResult;

  // Proxy state
  late final TextEditingController _proxyHostCtrl;
  late final TextEditingController _proxyPortCtrl;
  late bool _proxyEnabled;

  @override
  void initState() {
    super.initState();
    final AppSettings settings = ref.read(settingsProvider);
    _proxyHostCtrl = TextEditingController(text: settings.proxyHost);
    _proxyPortCtrl = TextEditingController(text: '${settings.proxyPort}');
    _proxyEnabled = settings.proxyEnabled;
  }

  @override
  void dispose() {
    _cancelToken?.cancel();
    _hostCtrl.dispose();
    _proxyHostCtrl.dispose();
    _proxyPortCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleSpeedTest() async {
    if (_runningSpeed) {
      _cancelToken?.cancel('Cancelled by user');
      setState(() {
        _runningSpeed = false;
        _stage = 'Stopped';
      });
      return;
    }

    final CancelToken token = CancelToken();
    setState(() {
      _cancelToken = token;
      _runningSpeed = true;
      _speedError = null;
      _stage = 'Connecting...';
      _progress = 0.05;
    });

    final Dio probeDio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 30),
      ),
    );
    try {
      final SpeedTestResult result = await runManualSpeedTest(
        dio: probeDio,
        downloadBytes: _payloadBytes,
        cancelToken: token,
        onStage: (String s, double p) {
          if (!mounted) return;
          setState(() {
            _stage = s;
            _progress = p;
          });
        },
      );
      await ref.read(lastSpeedResultProvider.notifier).save(result);
      AppHaptics.confirm();
      if (mounted) {
        setState(() {
          _runningSpeed = false;
          _stage = 'Complete';
          _progress = 1.0;
        });
      }
    } on DioException catch (e) {
      if (e.type != DioExceptionType.cancel) {
        AppHaptics.reject();
        if (mounted) {
          setState(() {
            _runningSpeed = false;
            _speedError = e.message ?? 'Could not complete speed probe.';
          });
        }
      }
    } catch (e) {
      AppHaptics.reject();
      if (mounted) {
        setState(() {
          _runningSpeed = false;
          _speedError = '$e';
        });
      }
    } finally {
      probeDio.close();
    }
  }

  Future<void> _inspectHost() async {
    setState(() => _inspectingHost = true);
    final HostDiagnosticResult res = await inspectHostDiagnostics(
      _hostCtrl.text,
    );
    if (!mounted) return;
    if (res.error == null) {
      AppHaptics.confirm();
    } else {
      AppHaptics.reject();
    }
    setState(() {
      _inspectingHost = false;
      _hostResult = res;
    });
  }

  Future<void> _applyProxy() async {
    final String host = _proxyHostCtrl.text.trim();
    final int? parsedPort = int.tryParse(_proxyPortCtrl.text.trim());
    if (_proxyEnabled && host.isEmpty) {
      AppHaptics.reject();
      setState(() => _proxyEnabled = false);
      if (mounted) {
        AppSnackbar.info(context, 'Enter a proxy host before enabling.');
      }
      return;
    }
    if (_proxyEnabled && (parsedPort == null || parsedPort < 1 || parsedPort > 65535)) {
      AppHaptics.reject();
      if (mounted) {
        AppSnackbar.info(context, 'Enter a valid port between 1 and 65535.');
      }
      return;
    }
    final int port = parsedPort ?? 8080;
    await ref
        .read(settingsProvider.notifier)
        .setProxy(
          enabled: _proxyEnabled,
          host: host,
          port: port,
        );
    AppHaptics.confirm();
    if (mounted) {
      AppSnackbar.info(
        context,
        _proxyEnabled ? 'HTTP proxy enabled.' : 'HTTP proxy disabled.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: 'Network & Speed',
      subtitle: 'Only probes when you tap run',
      above: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.screen,
          0,
          Space.screen,
          Space.sm,
        ),
        child: SegmentedToggle<NetworkSpeedTab>(
          options: const <(NetworkSpeedTab, String)>[
            (NetworkSpeedTab.speed, 'Speed test'),
            (NetworkSpeedTab.config, 'Config & DNS/TLS'),
          ],
          selected: _tab,
          onChanged: (NetworkSpeedTab v) => setState(() => _tab = v),
        ),
      ),
      children: _tab == NetworkSpeedTab.speed
          ? <Widget>[_buildSpeedTab(context)]
          : <Widget>[_buildConfigTab(context)],
    );
  }

  Widget _buildSpeedTab(BuildContext context) {
    final AppColors c = context.colors;
    final SpeedTestResult? last = ref.watch(lastSpeedResultProvider);
    final double dl = last?.downloadMbps ?? 0;
    final double ul = last?.uploadMbps ?? 0;
    final int ping = last?.latencyMs ?? 0;
    final int jitter = last?.jitterMs ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: <Widget>[
        Row(
          spacing: Space.md,
          children: <Widget>[
            Expanded(
              child: _SpeedMetricCard(
                label: 'Download',
                value: dl,
                unit: 'Mbps',
                decimals: 1,
                accent: c.primary,
              ),
            ),
            Expanded(
              child: _SpeedMetricCard(
                label: 'Upload',
                value: ul,
                unit: 'Mbps',
                decimals: 1,
                accent: c.hue(AppColors.catHues[1]),
              ),
            ),
          ],
        ),
        Row(
          spacing: Space.md,
          children: <Widget>[
            Expanded(
              child: _SpeedMetricCard(
                label: 'Latency',
                value: ping.toDouble(),
                unit: 'ms',
                decimals: 0,
                accent: c.success,
              ),
            ),
            Expanded(
              child: _SpeedMetricCard(
                label: 'Jitter',
                value: jitter.toDouble(),
                unit: 'ms',
                decimals: 0,
                accent: c.onSurfaceVariant,
              ),
            ),
          ],
        ),
        if (_runningSpeed)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.sm,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const ShapeLoader(size: 20),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Text(
                        _stage,
                        style: AppType.titleMedium.copyWith(color: c.onSurface),
                      ),
                    ),
                    Text(
                      '${(_progress * 100).round()}%',
                      style: AppType.monoLabelStrong.copyWith(color: c.primary),
                    ),
                  ],
                ),
                ClipRRect(
                  borderRadius: Radii.fullR,
                  child: LinearProgressIndicator(
                    value: _progress.clamp(0.05, 1.0),
                    minHeight: 6,
                  ),
                ),
              ],
            ),
          ),
        if (_speedError != null)
          AppCard(
            danger: true,
            child: Text(
              _speedError!,
              style: AppType.bodyMedium.copyWith(color: c.onDangerContainer),
            ),
          ),
        const SectionHeader(label: 'Sample size'),
        Wrap(
          spacing: Space.sm,
          runSpacing: PillChip.runSpacing,
          children: <Widget>[
            for (final (int bytes, String label) in const <(int, String)>[
              (256 * 1024, '256 KB'),
              (1024 * 1024, '1 MB'),
              (5 * 1024 * 1024, '5 MB'),
            ])
              PillChip(
                label: label,
                selected: _payloadBytes == bytes,
                onTap: _runningSpeed
                    ? null
                    : () => setState(() => _payloadBytes = bytes),
              ),
          ],
        ),
        AppButton(
          label: _runningSpeed ? 'Stop speed test' : 'Run speed test',
          icon: _runningSpeed ? Icons.stop_rounded : Icons.speed_rounded,
          type: _runningSpeed ? AppButtonType.danger : AppButtonType.primary,
          fullWidth: true,
          onPressed: _toggleSpeedTest,
        ),
        if (last != null)
          Text(
            'Last tested ${Fmt.relative(last.measuredAt)} against Cloudflare edge.',
            style: AppType.bodySmall.copyWith(color: c.onSurfaceVariant),
          ),
      ],
    );
  }

  Widget _buildConfigTab(BuildContext context) {
    final AppColors c = context.colors;
    final AsyncValue<DeviceNetworkSnapshot> snapAsync = ref.watch(
      deviceNetworkSnapshotProvider,
    );
    final DeviceNetworkSnapshot snap =
        snapAsync.value ?? const DeviceNetworkSnapshot();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        SectionHeader(
          label: 'Device network',
          trailing: AppButton(
            label: 'Refresh',
            compact: true,
            type: AppButtonType.text,
            onPressed: () => ref.invalidate(deviceNetworkSnapshotProvider),
          ),
        ),
        RowGroup(
          children: <Widget>[
            AppRow(
              title: 'Active transport',
              subtitle: snap.transports.isEmpty
                  ? (snap.connected ? 'Connected' : 'Offline')
                  : snap.transports.join(' + '),
            ),
            if (snap.interfaceName != null)
              AppRow(title: 'Interface', subtitle: snap.interfaceName),
            AppRow(
              title: 'Link status',
              subtitle:
                  '${snap.validated ? 'Validated internet' : 'Local/unvalidated'}'
                  ' · ${snap.metered ? 'Metered' : 'Unmetered'}',
            ),
            if (snap.dnsServers.isNotEmpty)
              AppRow(
                title: 'System DNS',
                subtitle: snap.dnsServers.join(', '),
              ),
            if (snap.localIps.isNotEmpty)
              AppRow(
                title: 'Local addresses',
                subtitle: snap.localIps.take(4).join(' · '),
              ),
            if (snap.mtu != null || snap.downstreamKbps != null)
              AppRow(
                title: 'Capabilities',
                subtitle: [
                  if (snap.mtu != null && snap.mtu! > 0) 'MTU ${snap.mtu}',
                  if (snap.downstreamKbps != null && snap.downstreamKbps! > 0)
                    'Down ${(snap.downstreamKbps! / 1000).toStringAsFixed(0)} Mbps link',
                ].join(' · '),
              ),
          ],
        ),
        const SizedBox(height: Space.sm),
        const SectionHeader(label: 'HTTP proxy for requests'),
        RowGroup(
          children: <Widget>[
            SwitchRow(
              icon: Icons.vpn_lock_rounded,
              label: 'Use custom HTTP proxy',
              note: 'Routes Compose / Send requests through a local proxy',
              value: _proxyEnabled,
              onChanged: (bool v) {
                setState(() => _proxyEnabled = v);
                _applyProxy();
              },
            ),
          ],
        ),
        Row(
          spacing: Space.md,
          children: <Widget>[
            Expanded(
              flex: 2,
              child: LabelledField(
                label: 'Proxy host',
                controller: _proxyHostCtrl,
                hint: '10.0.2.2 or 192.168.1.50',
                mono: true,
              ),
            ),
            Expanded(
              child: LabelledField(
                label: 'Port',
                controller: _proxyPortCtrl,
                hint: '8080',
                keyboardType: TextInputType.number,
                mono: true,
              ),
            ),
          ],
        ),
        AppButton(
          label: 'Save proxy settings',
          compact: true,
          type: AppButtonType.secondary,
          onPressed: _applyProxy,
        ),
        const SizedBox(height: Space.sm),
        const SectionHeader(label: 'DNS, TCP & TLS inspector'),
        LabelledField(
          label: 'Hostname or URL',
          controller: _hostCtrl,
          hint: 'api.github.com',
          mono: true,
        ),
        AppButton(
          label: 'Inspect DNS & TLS',
          icon: Icons.verified_user_outlined,
          compact: true,
          isLoading: _inspectingHost,
          onPressed: _inspectHost,
        ),
        if (_hostResult != null)
          _hostResult!.error != null
              ? AppCard(
                  danger: true,
                  child: Text(
                    _hostResult!.error!,
                    style: AppType.bodyMedium.copyWith(
                      color: c.onDangerContainer,
                    ),
                  ),
                )
              : RowGroup(
                  children: <Widget>[
                    AppRow(
                      title: '${_hostResult!.host}:${_hostResult!.port}',
                      subtitle: _hostResult!.addresses.join(', '),
                    ),
                    AppRow(
                      title: 'Handshake timings',
                      subtitle: [
                        if (_hostResult!.dnsMs != null)
                          'DNS ${_hostResult!.dnsMs} ms',
                        if (_hostResult!.tcpMs != null)
                          'TCP ${_hostResult!.tcpMs} ms',
                        if (_hostResult!.tlsMs != null)
                          'TLS ${_hostResult!.tlsMs} ms',
                      ].join(' · '),
                    ),
                    if (_hostResult!.certSubject != null)
                      AppRow(
                        title: 'Certificate subject',
                        subtitle: _hostResult!.certSubject,
                      ),
                    if (_hostResult!.certIssuer != null)
                      AppRow(
                        title: 'Issuer',
                        subtitle: _hostResult!.certIssuer,
                      ),
                    if (_hostResult!.certValidUntil != null)
                      AppRow(
                        title: 'Valid until',
                        subtitle: '${_hostResult!.certValidUntil!.toLocal()}',
                      ),
                  ],
                ),
      ],
    );
  }
}

class _SpeedMetricCard extends StatelessWidget {
  const _SpeedMetricCard({
    required this.label,
    required this.value,
    required this.unit,
    required this.decimals,
    required this.accent,
  });

  final String label;
  final double value;
  final String unit;
  final int decimals;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return AppCard(
      padding: const EdgeInsets.all(Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.xs,
        children: <Widget>[
          Text(
            label.toUpperCase(),
            style: AppType.sectionHeader.copyWith(color: c.onSurfaceVariant),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: Space.xs,
            children: <Widget>[
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: value == 0
                      ? Text('--', style: AppType.figure.copyWith(color: accent))
                      : RollingNumber(
                          value: value,
                          format: (double v) => decimals == 0
                              ? v.round().toString()
                              : v.toStringAsFixed(decimals),
                          style: AppType.figure.copyWith(color: accent),
                        ),
                ),
              ),
              Text(
                unit,
                style: AppType.monoLabel.copyWith(color: c.onSurfaceVariant),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
