import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/api_request.dart';
import '../../core/models/environment.dart';
import '../../core/models/explore_api.dart';
import '../../core/models/folder.dart';
import '../../core/models/history_entry.dart';
import '../../core/motion/motion.dart';
import '../../core/providers.dart';
import '../../core/routing/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/util/format.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/chips.dart';
import '../../core/widgets/section_header.dart';
import '../explore/explore_repository.dart';
import '../explore/explore_screen.dart';
import '../network/network_speed_service.dart';
import '../workspace/paste_curl_sheet.dart';
import '../workspace/workspace_controller.dart';
import 'home_widgets_config.dart';

/// Renders one configured Home dashboard widget by [id].
///
/// Data-gated widgets (`openRequests`) return `null` when empty so the
/// caller skips their slot and spacing cleanly.
class HomeWidgetBuilder {
  static Widget? build(
    BuildContext context,
    WidgetRef ref,
    HomeWidgetId id, {
    required bool hasData,
  }) {
    if (id == HomeWidgetId.openRequests && !hasData) return null;
    return switch (id) {
      HomeWidgetId.openRequests => const _OpenRequestsWidget(),
      HomeWidgetId.quickActions => const _QuickActionsWidget(),
      HomeWidgetId.apiOfTheDay => const _ApiOfTheDayWidget(),
      HomeWidgetId.folders => const _FoldersWidget(),
      HomeWidgetId.activeEnvironment => const _ActiveEnvironmentWidget(),
      HomeWidgetId.networkSpeed => const _NetworkSpeedWidget(),
      HomeWidgetId.devTools => const _DevToolsWidget(),
      HomeWidgetId.recentHistory => const _RecentHistoryWidget(),
    };
  }
}

class _OpenRequestsWidget extends ConsumerWidget {
  const _OpenRequestsWidget();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppColors c = context.colors;
    final WorkspaceState state = ref.watch(workspaceProvider);
    final List<WorkspaceTab> tabs = state.tabs;
    if (tabs.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.sm,
      children: <Widget>[
        SectionHeader(
          label: 'Open requests',
          note: '${tabs.length} open',
          trailing: AppButton(
            label: 'Workspace',
            compact: true,
            type: AppButtonType.text,
            onPressed: () => context.push(Routes.workspace),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.sm,
              children: <Widget>[
                for (int i = 0; i < tabs.length; i++)
                  Builder(
                    builder: (BuildContext context) {
                      final WorkspaceTab tab = tabs[i];
                      final bool active = i == state.activeIndex;
                      final String rawTitle = tab.draft.name.trim().isNotEmpty
                          ? tab.draft.name.trim()
                          : (tab.draft.url.trim().isNotEmpty
                                ? tab.draft.url.trim()
                                : 'Untitled');
                      return SizedBox(
                        width: 210,
                        child: AppCard(
                          selected: active,
                          padding: const EdgeInsets.all(Space.md),
                          onTap: () {
                            ref.read(workspaceProvider.notifier).focus(i);
                            context.push(Routes.workspace);
                          },
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            spacing: Space.sm,
                            children: <Widget>[
                              Row(
                                spacing: Space.xs,
                                children: <Widget>[
                                  MethodChip.auto(tab.draft.method),
                                  const Spacer(),
                                  if (tab.dirty)
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: c.primary,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                ],
                              ),
                              Text(
                                rawTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.titleSmall.copyWith(
                                  color: c.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickActionsWidget extends ConsumerWidget {
  const _QuickActionsWidget();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<ExploreApi> all =
        ref.watch(exploreApisProvider).value ?? const <ExploreApi>[];
    final List<ExploreApi> ready = <ExploreApi>[
      for (final ExploreApi a in all)
        if (a.auth == ApiAuth.none && a.https) a,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.sm,
      children: <Widget>[
        const SectionHeader(label: 'Quick actions'),
        Row(
          spacing: Space.sm,
          children: <Widget>[
            Expanded(
              child: _QuickTile(
                icon: Icons.add_rounded,
                label: 'New',
                sublabel: 'Request',
                primary: true,
                onTap: () {
                  ref.read(workspaceProvider.notifier).openBlank();
                  context.push(Routes.workspace);
                },
              ),
            ),
            Expanded(
              child: _QuickTile(
                icon: Icons.content_paste_go_rounded,
                label: 'Paste cURL',
                sublabel: 'Import',
                onTap: () => showPasteCurlSheet(context, ref),
              ),
            ),
            Expanded(
              child: _QuickTile(
                icon: Icons.casino_outlined,
                label: 'Random API',
                sublabel: 'Try one',
                onTap: () {
                  if (ready.isEmpty) {
                    context.go(Routes.explore);
                    return;
                  }
                  final ExploreApi pick =
                      ready[math.Random().nextInt(ready.length)];
                  context.push(Routes.exploreApi(pick.name));
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.icon,
    required this.label,
    required this.sublabel,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final String sublabel;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.md,
      ),
      selected: primary,
      onTap: () {
        AppHaptics.tick();
        onTap();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.xs,
        children: <Widget>[
          Icon(
            icon,
            size: 22,
            color: primary ? c.onPrimaryContainer : c.primary,
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.titleSmall.copyWith(color: c.onSurface),
          ),
          Text(
            sublabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.bodySmall.copyWith(color: c.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _ApiOfTheDayWidget extends ConsumerWidget {
  const _ApiOfTheDayWidget();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppColors c = context.colors;
    final List<ExploreApi> all =
        ref.watch(exploreApisProvider).value ?? const <ExploreApi>[];
    final List<ExploreApi> ready = <ExploreApi>[
      for (final ExploreApi a in all)
        if (a.auth == ApiAuth.none && a.https) a,
    ];
    if (ready.isEmpty) return const SizedBox.shrink();

    final DateTime now = DateTime.now();
    final int seed = now.year * 372 + now.month * 31 + now.day;
    final ExploreApi api = ready[seed % ready.length];
    final ApiSample sample = api.samples.isNotEmpty
        ? api.samples.first
        : const ApiSample();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.sm,
      children: <Widget>[
        SectionHeader(
          label: 'API of the day',
          note: api.category,
          accent: true,
        ),
        AppCard(
          onTap: () => context.push(Routes.exploreApi(api.name)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.sm,
            children: <Widget>[
              Row(
                spacing: Space.sm,
                children: <Widget>[
                  MethodChip.auto(sample.method),
                  Expanded(
                    child: Text(
                      api.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.titleMedium.copyWith(color: c.onSurface),
                    ),
                  ),
                ],
              ),
              Text(
                api.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodyMedium.copyWith(color: c.onSurfaceVariant),
              ),
              Row(
                spacing: Space.sm,
                children: <Widget>[
                  Expanded(
                    child: AppButton(
                      label: 'Try sample',
                      compact: true,
                      icon: Icons.play_arrow_rounded,
                      onPressed: () =>
                          openAsRequest(context, ref, api, sample: sample),
                    ),
                  ),
                  AppButton(
                    label: 'Details',
                    compact: true,
                    type: AppButtonType.secondary,
                    onPressed: () => context.push(Routes.exploreApi(api.name)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FoldersWidget extends ConsumerWidget {
  const _FoldersWidget();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppColors c = context.colors;
    final List<Folder> folders =
        ref.watch(foldersProvider).value ?? const <Folder>[];
    final List<ApiRequest> requests =
        ref.watch(requestsProvider).value ?? const <ApiRequest>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.sm,
      children: <Widget>[
        SectionHeader(
          label: 'Folders & Requests',
          note: '${folders.length} folders · ${requests.length} requests',
          trailing: AppButton(
            label: 'See all',
            compact: true,
            type: AppButtonType.text,
            onPressed: () => context.push(Routes.collections),
          ),
        ),
        if (folders.isEmpty && requests.isEmpty)
          AppCard(
            onTap: () => context.push(Routes.collections),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.sm,
              children: <Widget>[
                Text(
                  'Build your API library',
                  style: AppType.titleMedium.copyWith(color: c.onSurface),
                ),
                Text(
                  'Create folders manually, import Postman / cURL files, or bookmark APIs from Explore.',
                  style: AppType.bodyMedium.copyWith(color: c.onSurfaceVariant),
                ),
                Row(
                  spacing: Space.sm,
                  children: <Widget>[
                    AppButton(
                      label: 'Open Folders',
                      compact: true,
                      type: AppButtonType.secondary,
                      onPressed: () => context.push(Routes.collections),
                    ),
                    AppButton(
                      label: 'Browse Explore',
                      compact: true,
                      type: AppButtonType.text,
                      onPressed: () => context.go(Routes.explore),
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          RowGroup(
            children: <Widget>[
              for (final Folder f in folders.take(3))
                AppRow(
                  leading: Icon(
                    Icons.folder_outlined,
                    size: IconSpec.small,
                    color: c.primary,
                  ),
                  title: f.name,
                  subtitle:
                      '${requests.where((ApiRequest r) => r.folderId == f.id).length} requests',
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    size: IconSpec.small,
                    color: c.iconMuted,
                  ),
                  onTap: () => context.push(Routes.collections),
                ),
              if (folders.isEmpty)
                for (final ApiRequest r in requests.take(3))
                  AppRow(
                    leading: MethodChip.auto(r.method),
                    title: r.name.isEmpty ? r.url : r.name,
                    subtitle: r.url,
                    onTap: () {
                      ref.read(workspaceProvider.notifier).open(r);
                      context.push(Routes.workspace);
                    },
                  ),
            ],
          ),
      ],
    );
  }
}

class _ActiveEnvironmentWidget extends ConsumerWidget {
  const _ActiveEnvironmentWidget();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppColors c = context.colors;
    final Environment? active = ref.watch(activeEnvironmentProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.sm,
      children: <Widget>[
        SectionHeader(
          label: 'Active environment',
          trailing: AppButton(
            label: 'Manage',
            compact: true,
            type: AppButtonType.text,
            onPressed: () => context.push(Routes.environments),
          ),
        ),
        RowGroup(
          children: <Widget>[
            AppRow(
              leading: active == null
                  ? const EnvTile.none(size: 36, radius: Radii.squircle)
                  : EnvTile(
                      icon: active.icon.glyph,
                      colourIndex: active.colour,
                      size: 36,
                      radius: Radii.squircle,
                    ),
              title: active?.name ?? 'No active environment',
              subtitle: active == null
                  ? 'Tap to select or create variables'
                  : '${active.variables.length} variables configured',
              trailing: Icon(
                Icons.chevron_right_rounded,
                size: IconSpec.small,
                color: c.iconMuted,
              ),
              onTap: () => context.push(
                active == null
                    ? Routes.environments
                    : Routes.environment(active.id),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _NetworkSpeedWidget extends ConsumerWidget {
  const _NetworkSpeedWidget();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppColors c = context.colors;
    final DeviceNetworkSnapshot? net = ref
        .watch(deviceNetworkSnapshotProvider)
        .value;
    final SpeedTestResult? speed = ref.watch(lastSpeedResultProvider);
    final String transport = net == null || net.transports.isEmpty
        ? (net?.connected == true ? 'Connected' : 'Local check')
        : net.transports.join(' + ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.sm,
      children: <Widget>[
        SectionHeader(
          label: 'Network & Speed',
          note: transport,
          trailing: AppButton(
            label: 'Open',
            compact: true,
            type: AppButtonType.text,
            onPressed: () => context.push(Routes.networkSpeed),
          ),
        ),
        AppCard(
          onTap: () => context.push(Routes.networkSpeed),
          child: Row(
            spacing: Space.md,
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.primaryContainer,
                  borderRadius: Radii.squircleR,
                ),
                child: Icon(
                  Icons.speed_rounded,
                  size: 20,
                  color: c.onPrimaryContainer,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: <Widget>[
                    Text(
                      speed == null
                          ? 'Speed test, DNS/TLS & proxy'
                          : '${speed.downloadMbps.toStringAsFixed(1)} Mbps down · '
                                '${speed.latencyMs} ms ping',
                      style: AppType.titleSmall.copyWith(color: c.onSurface),
                    ),
                    Text(
                      speed == null
                          ? 'Tap to inspect connection or measure speed'
                          : 'Tested ${Fmt.relative(speed.measuredAt)} · Tap for tools',
                      style: AppType.bodySmall.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: IconSpec.small,
                color: c.iconMuted,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DevToolsWidget extends StatelessWidget {
  const _DevToolsWidget();

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.sm,
      children: <Widget>[
        SectionHeader(
          label: 'Dev tools',
          trailing: AppButton(
            label: 'Open all',
            compact: true,
            type: AppButtonType.text,
            onPressed: () => context.push(Routes.devTools),
          ),
        ),
        AppCard(
          onTap: () => context.push(Routes.devTools),
          child: Row(
            spacing: Space.md,
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.surfaceContainerHigh,
                  borderRadius: Radii.squircleR,
                ),
                child: Icon(
                  Icons.handyman_outlined,
                  size: 20,
                  color: c.primary,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: <Widget>[
                    Text(
                      'JWT Decoder, JSON, Hash & Codecs',
                      style: AppType.titleSmall.copyWith(color: c.onSurface),
                    ),
                    Text(
                      'Includes Beautify JSON in JWT, Base64, HMAC & Regex',
                      style: AppType.bodySmall.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: IconSpec.small,
                color: c.iconMuted,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RecentHistoryWidget extends ConsumerWidget {
  const _RecentHistoryWidget();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppColors c = context.colors;
    final List<HistoryEntry> history =
        ref.watch(historyProvider).value ?? const <HistoryEntry>[];
    if (history.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.sm,
      children: <Widget>[
        SectionHeader(
          label: 'Recent history',
          trailing: AppButton(
            label: 'See all',
            compact: true,
            type: AppButtonType.text,
            onPressed: () => context.push(Routes.history),
          ),
        ),
        RowGroup(
          children: <Widget>[
            for (final HistoryEntry h in history.take(3))
              AppRow(
                leading: MethodChip.auto(h.method),
                title: h.host + h.path,
                subtitle:
                    '${h.failure == null ? h.status : 'failed'} · '
                    '${Fmt.duration(h.durationMs)} · ${Fmt.relative(h.sentAt)}',
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  size: IconSpec.small,
                  color: c.iconMuted,
                ),
                onTap: () {
                  ref.read(workspaceProvider.notifier).openFromHistory(h);
                  context.push(Routes.workspace);
                },
              ),
          ],
        ),
      ],
    );
  }
}
