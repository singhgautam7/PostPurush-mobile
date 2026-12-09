import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/api_request.dart';
import '../../core/models/environment.dart';
import '../../core/models/folder.dart';
import '../../core/models/history_entry.dart';
import '../../core/providers.dart';
import '../../core/routing/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/util/format.dart';
import '../../core/util/platform_surfaces.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/section_header.dart';
import '../settings/settings_controller.dart';
import '../workspace/paste_curl_sheet.dart';

/// More destination (Tab 3): full directory of every tool, page and setting
/// including Folders, Environments, Request History, Network & Speed, Dev tools,
/// Backup & Import, Customize Home, and App Info.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppColors c = context.colors;
    final AppSettings settings = ref.watch(settingsProvider);
    final List<Environment> environments =
        ref.watch(environmentsProvider).value ?? const <Environment>[];
    final Environment? active = ref.watch(activeEnvironmentProvider);
    final List<HistoryEntry> history =
        ref.watch(historyProvider).value ?? const <HistoryEntry>[];
    final List<Folder> folders =
        ref.watch(foldersProvider).value ?? const <Folder>[];
    final List<ApiRequest> requests =
        ref.watch(requestsProvider).value ?? const <ApiRequest>[];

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
                        icon: Icons.folder_open_rounded,
                        tintIndex: 0,
                        label: 'Folders & Requests',
                        subtitle: 'Browse saved folders and endpoints',
                        value: '${requests.length}',
                        onTap: () => context.push(Routes.collections),
                      ),
                      _Row(
                        icon: Icons.public_rounded,
                        tintIndex: 1,
                        label: 'Environments',
                        subtitle: 'Base URLs and secret keys',
                        value: environments.isEmpty
                            ? 'none'
                            : (active?.name ?? '${environments.length}'),
                        onTap: () => context.push(Routes.environments),
                      ),
                      _Row(
                        icon: Icons.history_rounded,
                        tintIndex: 2,
                        label: 'Request history',
                        subtitle: 'Inspect, replay and diff past runs',
                        value: history.isEmpty
                            ? '0'
                            : Fmt.thousands(history.length),
                        onTap: () => context.push(Routes.history),
                      ),
                      _Row(
                        icon: Icons.content_paste_rounded,
                        tintIndex: 3,
                        label: 'Paste cURL',
                        subtitle: 'Parse cURL into a workspace tab',
                        value: '',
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
                        tintIndex: 4,
                        label: 'Network & Speed',
                        subtitle: 'Speed test, proxy, TLS check',
                        value: settings.proxyEnabled &&
                                settings.proxyHost.isNotEmpty
                            ? 'Proxy'
                            : 'Direct',
                        onTap: () => context.push(Routes.networkSpeed),
                      ),
                      _Row(
                        icon: Icons.code_rounded,
                        tintIndex: 5,
                        label: 'Dev tools',
                        subtitle: 'JWT, JSON, hashes and codecs',
                        value: '7 tools',
                        onTap: () => context.push(Routes.devTools),
                      ),
                      _Row(
                        icon: Icons.science_outlined,
                        tintIndex: 6,
                        label: 'Testing',
                        subtitle: 'Status assertions and load runs',
                        value: 'load · assert',
                        onTap: () => context.push(Routes.testing),
                      ),
                      _Row(
                        icon: Icons.description_outlined,
                        tintIndex: 0,
                        label: 'API docs',
                        subtitle: 'Markdown and PDF API docs',
                        value: folders.isEmpty
                            ? '0 folders'
                            : Fmt.count(
                                folders
                                    .where((Folder f) => f.parentId == null)
                                    .length,
                                'folder',
                              ),
                        onTap: () => context.push(Routes.apiDocs),
                      ),
                      _Row(
                        icon: Icons.bar_chart_rounded,
                        tintIndex: 1,
                        label: 'Analytics',
                        subtitle: 'Response times and status counts',
                        value: history.isEmpty
                            ? 'empty'
                            : '${Fmt.thousands(history.length)} sent',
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
                        tintIndex: 2,
                        label: 'Backup & Import',
                        subtitle: 'JSON export, Postman v2.1 and cURL',
                        value: '',
                        onTap: () => context.push(Routes.data),
                      ),
                      _Row(
                        icon: Icons.dashboard_customize_outlined,
                        tintIndex: 3,
                        label: 'Customize Home',
                        subtitle: 'Configure Home sections and order',
                        value: '',
                        onTap: () => context.push(Routes.editHomeWidgets),
                      ),
                      _Row(
                        icon: Icons.settings_outlined,
                        tintIndex: 4,
                        label: 'Settings',
                        subtitle: 'Look, timeouts, headers and history',
                        value: _themeSummary(settings),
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
                        tintIndex: 5,
                        label: 'Privacy',
                        subtitle: 'On-device storage and network rules',
                        value: 'Local',
                        onTap: () => context.push(Routes.privacy),
                      ),
                      _Row(
                        icon: Icons.security_rounded,
                        tintIndex: 6,
                        label: 'Permissions',
                        subtitle: 'Internet and connection state',
                        value: '2 declared',
                        onTap: () => context.push(Routes.permissions),
                      ),
                      _Row(
                        icon: Icons.info_outline_rounded,
                        tintIndex: 0,
                        label: 'About',
                        subtitle: 'Version, policy and credits',
                        value: ref.watch(appVersionProvider).value?.name ??
                            AboutInfo.fallbackVersion,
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

  static String _themeSummary(AppSettings s) {
    final String colour = s.dynamicColor ? 'Wallpaper' : s.family.name;
    final String mode = switch (s.themeMode) {
      ThemeMode.light => 'Light',
      ThemeMode.dark => 'Dark',
      ThemeMode.system => 'System',
    };
    return '$colour · $mode';
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.tintIndex,
    required this.label,
    required this.subtitle,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final int tintIndex;
  final String label;
  final String subtitle;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return AppRow(
      title: label,
      subtitle: subtitle,
      count: value.isEmpty ? null : value,
      leading: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.catContainer(tintIndex),
          borderRadius: Radii.squircleR,
        ),
        child: Icon(icon, size: IconSpec.small, color: c.cat(tintIndex)),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: IconSpec.small,
        color: c.onSurfaceMuted,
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
