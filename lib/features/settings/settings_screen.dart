import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/key_value.dart';
import '../../core/motion/motion.dart';
import '../../core/providers.dart';
import '../../core/routing/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/util/ids.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/chips.dart';
import '../../core/widgets/fields.dart';
import '../../core/widgets/key_value_editor.dart';
import '../../core/widgets/section_header.dart';
import 'settings_controller.dart';
import 'widgets/floating_header_sheet.dart';
import 'widgets/text_size_sheet.dart';

/// Grouped settings hub aligned with Kuber: Look, Requests & Time,
/// History & Data, and Privacy & About.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppColors c = context.colors;
    final AppSettings s = ref.watch(settingsProvider);

    return PageScaffold(
      title: 'Settings',
      children: <Widget>[
        const SectionHeader(label: 'Appearance & Behaviour'),
        const SizedBox(height: Space.row),
        RowGroup(
          children: <Widget>[
            _GroupRow(
              icon: Icons.palette_outlined,
              title: 'Look',
              subtitle: 'Theme, text size, header and haptics',
              onTap: () => context.push(Routes.settingsLook),
            ),
            _GroupRow(
              icon: Icons.tune_rounded,
              title: 'Requests & Time',
              subtitle: 'Timeouts, redirects, SSL and timestamps',
              onTap: () => context.push(Routes.settingsRequests),
            ),
          ],
        ),
        const SizedBox(height: Space.section),
        const SectionHeader(label: 'History & Data'),
        const SizedBox(height: Space.row),
        RowGroup(
          children: <Widget>[
            _GroupRow(
              icon: Icons.sync_alt_rounded,
              title: 'Backup & Import',
              subtitle: 'JSON, Postman v2.1 and cURL',
              onTap: () => context.push(Routes.data),
            ),
            _GroupRow(
              icon: Icons.schedule_rounded,
              title: 'Keep history',
              subtitle: 'Prune old entries on launch',
              count: '${s.historyDays} days',
              onTap: () => _pickRetention(context, ref, s),
            ),
            _GroupRow(
              icon: Icons.delete_outline_rounded,
              title: 'Clear history',
              subtitle: 'Saved folders and environments stay',
              onTap: () async {
                final bool ok = await confirmDialog(
                  context,
                  title: 'Clear history?',
                  message:
                      'Every entry goes. Saved requests and folders are '
                      'not touched.',
                  confirmLabel: 'Clear',
                );
                if (ok) await ref.read(historyRepositoryProvider).clear();
              },
            ),
          ],
        ),
        const SizedBox(height: Space.section),
        const SectionHeader(label: 'Privacy & Info'),
        const SizedBox(height: Space.row),
        RowGroup(
          children: <Widget>[
            _GroupRow(
              icon: Icons.shield_outlined,
              title: 'Privacy policy',
              subtitle: 'On device only',
              onTap: () => context.push(Routes.privacy),
            ),
            _GroupRow(
              icon: Icons.security_rounded,
              title: 'Permissions',
              subtitle: 'Internet & network state',
              onTap: () => context.push(Routes.permissions),
            ),
            _GroupRow(
              icon: Icons.waving_hand_outlined,
              title: 'Welcome guide',
              subtitle: 'Replay onboarding walkthrough',
              onTap: () => context.push(Routes.welcome),
            ),
            _GroupRow(
              icon: Icons.info_outline_rounded,
              title: 'About',
              subtitle: 'Local-first API client',
              onTap: () => context.push(Routes.about),
            ),
          ],
        ),
        const SizedBox(height: Space.section),
        Row(
          spacing: Space.sm,
          children: <Widget>[
            Icon(
              Icons.lock_outline_rounded,
              size: 16,
              color: c.onSurfaceMuted,
            ),
            Expanded(
              child: Text(
                'No account, no sync. Your data stays on this device.',
                style: AppType.bodySmall.copyWith(color: c.onSurfaceMuted),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _pickRetention(
    BuildContext context,
    WidgetRef ref,
    AppSettings s,
  ) async {
    final int? chosen = await showAppSheet<int>(
      context: context,
      title: 'Keep history',
      subtitle: 'older entries are deleted on launch',
      builder: (BuildContext context) => RowGroup(
        onSurface: true,
        children: <Widget>[
          for (final int days in AppSettings.historyChoices)
            AppRow(
              title: days == 365 ? 'One year' : '$days days',
              minHeight: 52,
              selected: s.historyDays == days,
              trailing: SizedBox(
                width: IconSpec.tapTarget,
                height: IconSpec.tapTarget,
                child: Center(
                  child: Icon(
                    s.historyDays == days
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: IconSpec.size,
                  ),
                ),
              ),
              onTap: () => Navigator.of(context).pop(days),
            ),
        ],
      ),
    );
    if (chosen != null) {
      await ref.read(settingsProvider.notifier).setHistoryDays(chosen);
    }
  }
}

/// Settings -> Look: Theme, Text size, Floating header, Home widgets, Haptics.
/// Motion tier is derived automatically from device RAM and OS flags.
class LookSettingsScreen extends ConsumerWidget {
  const LookSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppColors c = context.colors;
    final AppSettings s = ref.watch(settingsProvider);
    final FloatingHeaderMode headerMode = ref.watch(floatingHeaderProvider);
    final bool haptics = ref.watch(hapticsEnabledProvider);
    final int pct = (s.textScale * 100).round();

    return PageScaffold(
      title: 'Look',
      children: <Widget>[
        const SectionHeader(label: 'Surface & Type'),
        const SizedBox(height: Space.row),
        RowGroup(
          children: <Widget>[
            _GroupRow(
              icon: Icons.palette_outlined,
              title: 'Theme',
              subtitle: 'Palette, dark mode, pure black',
              count: s.dynamicColor ? 'Wallpaper' : s.family.name,
              onTap: () => context.push(Routes.theme),
            ),
            _GroupRow(
              icon: Icons.format_size_rounded,
              title: 'Text size',
              subtitle: 'Scale text across the app',
              count: '${textSizeLabel(s.textSizeLevel)} ($pct%)',
              onTap: () => TextSizeSheet.show(context),
            ),
            _GroupRow(
              icon: Icons.view_day_outlined,
              title: 'Floating header',
              subtitle: 'Header pill scroll behaviour',
              count: floatingHeaderName(headerMode),
              onTap: () => FloatingHeaderSheet.show(context),
            ),
            _GroupRow(
              icon: Icons.dashboard_customize_outlined,
              title: 'Home widgets',
              subtitle: 'Choose and reorder Home sections',
              onTap: () => context.push(Routes.editHomeWidgets),
            ),
          ],
        ),
        const SizedBox(height: Space.section),
        const SectionHeader(label: 'Touch'),
        const SizedBox(height: Space.row),
        RowGroup(
          children: <Widget>[
            SwitchRow(
              label: 'Haptic feedback',
              note: 'Subtle taps on switches, selections and pulls',
              icon: Icons.vibration_rounded,
              value: haptics,
              onChanged: (bool v) =>
                  ref.read(hapticsEnabledProvider.notifier).set(v),
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        Text(
          'Motion speed adapts automatically to device memory and Android '
          'accessibility settings.',
          style: AppType.bodySmall.copyWith(color: c.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// Settings -> Requests & Time: Wire timeouts, default headers, TLS & format.
class RequestsSettingsScreen extends ConsumerWidget {
  const RequestsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppSettings s = ref.watch(settingsProvider);
    final SettingsController controller = ref.read(settingsProvider.notifier);

    return PageScaffold(
      title: 'Requests & Time',
      children: <Widget>[
        const SectionHeader(label: 'Wire', note: 'what goes out'),
        const SizedBox(height: Space.row),
        RowGroup(
          children: <Widget>[
            _GroupRow(
              icon: Icons.timer_outlined,
              title: 'Timeout',
              subtitle: 'Wait before aborting request',
              count: '${s.timeoutSeconds} s',
              onTap: () => _pickTimeout(context, ref, s),
            ),
            _GroupRow(
              icon: Icons.list_alt_rounded,
              title: 'Default headers',
              subtitle: 'Added unless request overrides',
              count: s.defaultHeaders.isEmpty
                  ? 'none'
                  : '${s.defaultHeaders.length}',
              onTap: () => context.push(Routes.defaultHeaders),
            ),
            _GroupRow(
              icon: Icons.lan_outlined,
              title: 'HTTP proxy & Network',
              subtitle: 'Custom HTTP proxy, DNS and speed test',
              count: s.proxyEnabled && s.proxyHost.isNotEmpty
                  ? 'Proxy'
                  : 'Direct',
              onTap: () => context.push(Routes.networkSpeed),
            ),
            SwitchRow(
              label: 'Follow redirects',
              note: 'Follow 3xx responses automatically',
              icon: Icons.call_split_rounded,
              value: s.followRedirects,
              onChanged: (bool value) =>
                  controller.setFollowRedirects(value: value),
            ),
            SwitchRow(
              label: 'Verify SSL certificates',
              note: 'Turn off only for local self-signed servers',
              icon: Icons.lock_outline_rounded,
              value: s.verifySsl,
              onChanged: (bool value) async {
                if (value) {
                  await controller.setVerifySsl(value: true);
                  return;
                }
                final bool ok = await confirmDialog(
                  context,
                  title: 'Stop verifying certificates?',
                  message:
                      'A request could then be intercepted without warning. '
                      'Only do this for a local server with a self-signed '
                      'certificate, and turn it back on afterwards.',
                  confirmLabel: 'Turn off',
                );
                if (ok) await controller.setVerifySsl(value: false);
              },
            ),
          ],
        ),
        const SizedBox(height: Space.section),
        const SectionHeader(label: 'Time format'),
        const SizedBox(height: Space.row),
        SegmentedToggle<TimeStyle>(
          options: const <(TimeStyle, String)>[
            (TimeStyle.relative, 'Relative'),
            (TimeStyle.absolute, 'Absolute'),
          ],
          badges: const <Object?, String>{
            TimeStyle.relative: '2 min ago',
            TimeStyle.absolute: '14:07',
          },
          selected: s.timeStyle,
          onChanged: controller.setTimeStyle,
        ),
      ],
    );
  }

  Future<void> _pickTimeout(
    BuildContext context,
    WidgetRef ref,
    AppSettings s,
  ) async {
    final int? chosen = await showAppSheet<int>(
      context: context,
      title: 'Timeout',
      subtitle: 'how long to wait before giving up',
      builder: (BuildContext context) => RowGroup(
        onSurface: true,
        children: <Widget>[
          for (final int seconds in AppSettings.timeoutChoices)
            AppRow(
              title: '$seconds seconds',
              minHeight: 52,
              selected: s.timeoutSeconds == seconds,
              trailing: SizedBox(
                width: IconSpec.tapTarget,
                height: IconSpec.tapTarget,
                child: Center(
                  child: Icon(
                    s.timeoutSeconds == seconds
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: IconSpec.size,
                  ),
                ),
              ),
              onTap: () => Navigator.of(context).pop(seconds),
            ),
        ],
      ),
    );
    if (chosen != null) {
      await ref.read(settingsProvider.notifier).setTimeout(chosen);
    }
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.count,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return AppRow(
      title: title,
      subtitle: subtitle,
      count: count,
      minHeight: 72,
      leading: AppIconTile(icon: icon),
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: 20,
        color: c.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}

/// The default-headers page. The same key/value editor as the request tabs, so
/// it behaves identically, including bulk edit.
class DefaultHeadersScreen extends ConsumerStatefulWidget {
  const DefaultHeadersScreen({super.key});

  @override
  ConsumerState<DefaultHeadersScreen> createState() =>
      _DefaultHeadersScreenState();
}

class _DefaultHeadersScreenState extends ConsumerState<DefaultHeadersScreen> {
  late List<KeyValueRow> _rows = <KeyValueRow>[
    for (final MapEntry<String, String> e
        in ref.read(settingsProvider).defaultHeaders.entries)
      KeyValueRow(id: newId(), key: e.key, value: e.value),
  ];

  Future<void> _save(List<KeyValueRow> rows) async {
    setState(() => _rows = rows);
    await ref.read(settingsProvider.notifier).setDefaultHeaders(
      <String, String>{
        for (final KeyValueRow r in rows.active) r.key: r.value,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return PageScaffold(
      title: 'Default headers',
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(bottom: Space.lg),
          child: Text(
            'Added to every request, unless the request sets the same name '
            'itself.',
            style: AppType.note.copyWith(color: c.onSurfaceVariant),
          ),
        ),
        KeyValueEditor(
          rows: _rows,
          addLabel: 'Add header',
          emptyNote: 'Nothing is added to your requests at the moment.',
          reorderable: false,
          onChanged: _save,
        ),
      ],
    );
  }
}
