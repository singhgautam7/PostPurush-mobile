import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion/motion.dart';
import '../../core/routing/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_icon_button.dart';
import '../../core/widgets/app_menu.dart';
import '../workspace/workspace_controller.dart';
import 'home_widgets.dart';
import 'home_widgets_config.dart';

/// Home destination (Tab 0): configurable Kuber-style dashboard featuring
/// morphing greeting -> "Home" pill header and persistent user widget layout.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static String greeting() {
    final int hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 18) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<HomeWidgetPreference> config = ref.watch(homeWidgetsProvider);
    final bool hasOpenTabs = ref.watch(
      workspaceProvider.select((WorkspaceState s) => s.tabs.isNotEmpty),
    );
    final double bottom = MediaQuery.paddingOf(context).bottom;

    final List<Widget> widgets = <Widget>[];
    int animIndex = 0;
    for (final HomeWidgetPreference pref in config) {
      if (!pref.enabled) continue;
      final Widget? w = HomeWidgetBuilder.build(
        context,
        ref,
        pref.id,
        hasData: hasOpenTabs,
      );
      if (w == null) continue;
      widgets.add(
        StaggeredEntrance(
          index: animIndex++,
          child: Padding(
            padding: const EdgeInsets.only(bottom: Space.section),
            child: w,
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: context.colors.surface,
      body: HeaderPage(
      header: AppHeader(
        title: greeting(),
        pillTitle: 'Home',
        actions: <Widget>[
          AppIconButton(
            icon: Icons.tune_rounded,
            semanticLabel: 'Customize Home widgets',
            onPressed: () => context.push(Routes.editHomeWidgets),
          ),
          Builder(
            builder: (BuildContext anchor) => AppIconButton(
              icon: Icons.more_horiz_rounded,
              semanticLabel: 'More Home actions',
              onPressed: () async {
                final String? choice = await showAppMenu<String>(
                  context: context,
                  anchorContext: anchor,
                  entries: const <AppMenuEntry<String>>[
                    AppMenuEntry<String>(
                      value: Routes.editHomeWidgets,
                      label: 'Customize Home',
                      icon: Icons.dashboard_customize_outlined,
                    ),
                    AppMenuEntry<String>(
                      value: Routes.collections,
                      label: 'All folders',
                      icon: Icons.folder_outlined,
                    ),
                    AppMenuEntry<String>(
                      value: Routes.networkSpeed,
                      label: 'Network & Speed',
                      icon: Icons.speed_rounded,
                    ),
                    AppMenuEntry<String>(
                      value: Routes.devTools,
                      label: 'Dev tools',
                      icon: Icons.handyman_outlined,
                    ),
                    AppMenuEntry<String>(
                      value: Routes.history,
                      label: 'Request history',
                      icon: Icons.history_rounded,
                    ),
                    AppMenuEntry<String>(
                      value: Routes.data,
                      label: 'Backup & Import',
                      icon: Icons.import_export_rounded,
                    ),
                  ],
                );
                if (!context.mounted || choice == null) return;
                if (choice == Routes.collections) {
                  context.go(Routes.collections);
                } else {
                  unawaited(context.push<void>(choice));
                }
              },
            ),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          Space.screen,
          0,
          Space.screen,
          Space.bottomSafe + bottom,
        ),
        children: <Widget>[
          HeaderPage.gap(),
          const SizedBox(height: Space.sm),
          ...widgets,
          AppButton(
            label: 'Customize widgets',
            compact: true,
            icon: Icons.tune_rounded,
            type: AppButtonType.dotted,
            fullWidth: true,
            onPressed: () => context.push(Routes.editHomeWidgets),
          ),
        ],
      ),
    ),
    );
  }
}
