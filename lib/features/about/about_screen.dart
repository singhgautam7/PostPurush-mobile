import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/routing/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/util/platform_surfaces.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/section_header.dart';
import '../more/more_screen.dart';
import 'app_mark.dart';

/// Board 8. The local-first statement is the main content, with Legal and
/// Developer rows below it.
class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppColors c = context.colors;
    final AppVersion? version = ref.watch(appVersionProvider).value;
    return PageScaffold(
      title: 'About',
      children: <Widget>[
        Row(
          spacing: Space.lg,
          children: <Widget>[
            const AppMark(size: 64),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: <Widget>[
                  Text(
                    'PostPurush',
                    style: AppType.headerTitle.copyWith(color: c.onSurface),
                  ),
                  Text(
                    version?.toString() ?? AboutInfo.fallbackVersion,
                    style: AppType.monoLabel.copyWith(
                      color: c.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.xl),
        Text(
          'PostPurush stores everything on your device. No accounts, no sync, '
          'no tracking. Network checks and HTTP calls run only when you start '
          'them.',
          style: AppType.body.copyWith(height: 1.6, color: c.onSurface),
        ),
        const SizedBox(height: Space.section),
        const SectionHeader(label: 'Legal'),
        const SizedBox(height: Space.row),
        RowGroup(
          children: <Widget>[
            _AboutRow(
              icon: Icons.shield_outlined,
              title: 'Privacy policy',
              subtitle: 'On device only',
              onTap: () => context.push(Routes.privacy),
            ),
            _AboutRow(
              icon: Icons.security_rounded,
              title: 'Permissions',
              subtitle: 'Internet and network state',
              onTap: () => context.push(Routes.permissions),
            ),
          ],
        ),
        const SizedBox(height: Space.section),
        const SectionHeader(label: 'The developer'),
        const SizedBox(height: Space.row),
        RowGroup(
          children: <Widget>[
            _AboutRow(
              icon: Icons.person_outline_rounded,
              title: 'Gautam Rajeev Singh',
              subtitle: 'singhgautam.com',
              external: true,
              onTap: () => _open(context, AboutInfo.portfolio),
            ),
            _AboutRow(
              icon: Icons.apps_rounded,
              title: 'More apps',
              subtitle: 'Everything else on Google Play',
              external: true,
              onTap: () => _open(context, AboutInfo.moreApps),
            ),
            _AboutRow(
              icon: Icons.star_outline_rounded,
              title: 'Rate PostPurush',
              subtitle: 'Helps others find it',
              external: true,
              onTap: () => _open(context, AboutInfo.listing),
            ),
            _AboutRow(
              icon: Icons.share_outlined,
              title: 'Share PostPurush',
              onTap: () => SharePlus.instance.share(
                ShareParams(
                  text:
                      'PostPurush, a local-first API client for Android. '
                      '${AboutInfo.listing}',
                  subject: 'PostPurush',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.section),
        Text(
          'Built with Flutter. The bundled catalogue of public APIs comes from '
          'the public-apis project.',
          style: AppType.bodySmall.copyWith(color: c.onSurfaceVariant),
        ),
        const SizedBox(height: Space.lg),
        const MadeInIndia(),
      ],
    );
  }

  static Future<void> _open(BuildContext context, String url) async {
    final bool opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (opened || !context.mounted) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) AppSnackbar.info(context, 'Link copied instead');
  }
}

class _AboutRow extends StatelessWidget {
  const _AboutRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.external = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool external;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return AppRow(
      title: title,
      subtitle: subtitle,
      minHeight: 72,
      leading: AppIconTile(icon: icon),
      trailing: Icon(
        external ? Icons.open_in_new_rounded : Icons.chevron_right_rounded,
        size: 20,
        color: c.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}

class MadeInIndia extends StatelessWidget {
  const MadeInIndia({super.key});

  @override
  Widget build(BuildContext context) => Text(
    'Made with \u2764\ufe0f in India',
    textAlign: TextAlign.center,
    style: AppType.monoLabel.copyWith(color: context.colors.onSurfaceMuted),
  );
}

/// Permissions declared by PostPurush and what each permission covers.
class PermissionsScreen extends StatelessWidget {
  const PermissionsScreen({super.key});

  static const List<(IconData, String, String, String)> _entries =
      <(IconData, String, String, String)>[
        (
          Icons.cloud_outlined,
          'Internet',
          'android.permission.INTERNET · Declared',
          'Sends HTTP requests you compose, runs user-started load tests, and '
              'powers the Network & Speed inspector (speed tests to '
              'speed.cloudflare.com and DNS/TLS checks) only when you tap to '
              'start them. Never runs in the background.',
        ),
        (
          Icons.wifi_find_outlined,
          'Network state',
          'android.permission.ACCESS_NETWORK_STATE · Declared',
          'Reads current interface and connectivity status locally (Wi-Fi, '
              'cellular or offline and local IP interfaces) inside Network & '
              'Speed without transmitting anything.',
        ),
        (
          Icons.folder_open_outlined,
          'Files (backup & import)',
          'System picker only · Not declared',
          'Importing backups, Postman collections or cURL batches, and saving '
              'exports use Android Storage Access Framework via the system '
              'picker so PostPurush only reads the file you pick.',
        ),
        (
          Icons.notifications_none_rounded,
          'Notifications',
          'Not requested',
          'PostPurush runs no background jobs or push notifications.',
        ),
        (
          Icons.my_location_outlined,
          'Location, contacts, camera, microphone',
          'Not requested',
          'None of these are requested or accessed.',
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return PageScaffold(
      title: 'Permissions',
      children: <Widget>[
        for (final (IconData icon, String title, String badge, String body)
            in _entries)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.xs,
              children: <Widget>[
                Row(
                  spacing: Space.md,
                  children: <Widget>[
                    AppIconTile(icon: icon),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: <Widget>[
                          Text(
                            title,
                            style: AppType.titleMedium.copyWith(
                              color: c.onSurface,
                            ),
                          ),
                          Text(
                            badge,
                            style: AppType.monoLabel.copyWith(color: c.accent),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.xs),
                Text(
                  body,
                  style: AppType.body.copyWith(
                    height: 1.6,
                    color: c.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        Text(
          'Android settings can revoke network access at any time. Without '
          'internet access the app still opens and offline Dev Tools, saved '
          'folders, and history continue to work.',
          style: AppType.monoLabel.copyWith(color: c.onSurfaceMuted),
        ),
      ],
    );
  }
}

/// The privacy page, aligned with PRIVACY_POLICY.md.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    Widget paragraph(String title, String body) => Padding(
      padding: const EdgeInsets.only(bottom: Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.sm,
        children: <Widget>[
          Text(
            title.toUpperCase(),
            style: AppType.sectionHeader.copyWith(color: c.onSurfaceVariant),
          ),
          Text(
            body,
            style: AppType.body.copyWith(height: 1.6, color: c.onSurface),
          ),
        ],
      ),
    );

    return PageScaffold(
      title: 'Privacy',
      children: <Widget>[
        paragraph(
          'The short version',
          'Your requests, folders, environments and history are stored on '
              'this device and nowhere else. There is no account, no sync, and '
              'no server of ours for them to go to.',
        ),
        paragraph(
          'What leaves the device',
          'Four things, and you start all of them: the API requests you '
              'send (routed directly or through any local HTTP proxy you enter), '
              'speed tests or DNS/TLS probes you explicitly tap inside Network & '
              'Speed, documentation links you open in your browser, and items '
              'you share through Android.',
        ),
        paragraph(
          'Variables and secrets',
          'A variable is stored as you typed it, braces and all. It is filled '
              'in at the moment of sending, and the filled-in text is discarded '
              'afterwards, so a secret does not end up copied through your '
              'history. A variable marked secret is masked in the app and left '
              'out of exports unless you turn that off for one export.',
        ),
        paragraph(
          'Offline Dev tools',
          'JWT decoding, JSON formatting, timestamps, UUIDs, regex matching and '
              'hashes run 100% offline on device without touching the network.',
        ),
        paragraph(
          'What is never collected',
          'No name, email address or phone number. No location. No advertising '
              'identifier. No usage statistics, and no record of which APIs you '
              'call. PostPurush contains no analytics, crash reporting or '
              'advertising library of any kind.',
        ),
        paragraph(
          'Permissions',
          'Two network permissions are declared: INTERNET to send requests and '
              'user-triggered speed/DNS checks, and ACCESS_NETWORK_STATE to read '
              'Wi-Fi or cellular transport status locally. Backups use the '
              'system file picker.',
        ),
        paragraph(
          'Certificate verification',
          'Settings can turn off TLS certificate verification, so you can test '
              'a local server with a self-signed certificate. While it is off, a '
              'request could be intercepted without warning you. Turn it back on '
              'afterwards.',
        ),
        paragraph(
          'Your control',
          'Delete any request, folder, environment or history entry from '
              'inside the app. Clear all history from Settings or export a '
              'backup anytime. Uninstalling removes the local database and every '
              'preference with it.',
        ),
      ],
    );
  }
}
