import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routing/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/section_header.dart';
import '../workspace/paste_curl_sheet.dart';

/// More destination (Tab 4): full directory of every tool, page and setting.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppColors c = context.colors;

    return Scaffold(
      backgroundColor: c.surface,
      body: HeaderPage(
        header: const AppHeader(title: 'More'),
        body: CustomScrollView(
          slivers: <Widget>[
            HeaderPage.sliverGap(),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                Space.screen,
                Space.sm,
                Space.screen,
                Space.bottomSafe + MediaQuery.paddingOf(context).bottom,
              ),
              sliver: SliverList.list(
                children: <Widget>[
                  const SectionHeader(label: 'Workspace'),
                  const SizedBox(height: Space.row),
                  RowGroup(
                    children: <Widget>[
                      _Row(
                        icon: Icons.public_rounded,
                        label: 'Environments',
                        subtitle: 'Base URLs and secret keys',
                        onTap: () => context.push(Routes.environments),
                      ),
                      _Row(
                        icon: Icons.history_rounded,
                        label: 'Request history',
                        subtitle: 'Inspect, replay and diff past runs',
                        onTap: () => context.push(Routes.history),
                      ),
                      _Row(
                        icon: Icons.content_paste_rounded,
                        label: 'Paste cURL',
                        subtitle: 'Parse cURL into a workspace tab',
                        onTap: () => showPasteCurlSheet(context, ref),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.section),
                  const SectionHeader(label: 'Developer Tools'),
                  const SizedBox(height: Space.row),
                  RowGroup(
                    children: <Widget>[
                      _Row(
                        icon: Icons.speed_rounded,
                        label: 'Network & Speed',
                        subtitle: 'Speed test, proxy, TLS check',
                        onTap: () => context.push(Routes.networkSpeed),
                      ),
                      _Row(
                        icon: Icons.code_rounded,
                        label: 'Dev tools',
                        subtitle: 'JWT, JSON, hashes and codecs',
                        onTap: () => context.push(Routes.devTools),
                      ),
                      _Row(
                        icon: Icons.science_outlined,
                        label: 'Testing',
                        subtitle: 'Status assertions and load runs',
                        onTap: () => context.push(Routes.testing),
                      ),
                      _Row(
                        icon: Icons.description_outlined,
                        label: 'API docs',
                        subtitle: 'Markdown and PDF API docs',
                        onTap: () => context.push(Routes.apiDocs),
                      ),
                      _Row(
                        icon: Icons.bar_chart_rounded,
                        label: 'Analytics',
                        subtitle: 'Response times and status counts',
                        onTap: () => context.push(Routes.analytics),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.section),
                  const SectionHeader(label: 'App & Data'),
                  const SizedBox(height: Space.row),
                  RowGroup(
                    children: <Widget>[
                      _Row(
                        icon: Icons.sync_alt_rounded,
                        label: 'Backup & Import',
                        subtitle: 'JSON export, Postman v2.1 and cURL',
                        onTap: () => context.push(Routes.data),
                      ),
                      _Row(
                        icon: Icons.dashboard_customize_outlined,
                        label: 'Customize Home',
                        subtitle: 'Configure Home sections and order',
                        onTap: () => context.push(Routes.editHomeWidgets),
                      ),
                      _Row(
                        icon: Icons.settings_outlined,
                        label: 'Settings',
                        subtitle: 'Look, timeouts, headers and history',
                        onTap: () => context.push(Routes.settings),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.section),
                  const SectionHeader(label: 'About PostPurush'),
                  const SizedBox(height: Space.row),
                  RowGroup(
                    children: <Widget>[
                      _Row(
                        icon: Icons.shield_outlined,
                        label: 'Privacy',
                        subtitle: 'On-device storage and network rules',
                        onTap: () => context.push(Routes.privacy),
                      ),
                      _Row(
                        icon: Icons.security_rounded,
                        label: 'Permissions',
                        subtitle: 'Internet and connection state',
                        onTap: () => context.push(Routes.permissions),
                      ),
                      _Row(
                        icon: Icons.info_outline_rounded,
                        label: 'About',
                        subtitle: 'Version, policy and credits',
                        onTap: () => context.push(Routes.about),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.xl),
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
                          'No account, no sync. Your data stays on this '
                          'device.',
                          style: AppType.bodySmall.copyWith(
                            color: c.onSurfaceMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final AppColors c = context.colors;
    return AppRow(
      title: label,
      subtitle: subtitle,
      minHeight: 72,
      leading: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cs.secondaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 22, color: cs.onSecondaryContainer),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: 20,
        color: c.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}

/// Shared store links and first-frame fallback version string.
abstract final class AboutInfo {
  static const String fallbackVersion = 'v1.0.0';
  static const String portfolio = 'https://singhgautam.com';
  static const String moreApps =
      'https://play.google.com/store/apps/developer?id=Gautam+Rajeev+Singh';
  static const String listing =
      'https://play.google.com/store/apps/details?id=com.grs.postpurush';
}
