import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/nav_shell.dart';
import '../../app/transitions.dart';
import '../../features/about/about_screen.dart';
import '../../features/analytics/analytics_screen.dart';
import '../../features/api_docs/api_docs_screen.dart';
import '../../features/api_docs/doc_view_screen.dart';
import '../../features/collections/collections_screen.dart';
import '../../features/dev_tools/dev_tools_screen.dart';
import '../../features/environments/environment_editor_screen.dart';
import '../../features/environments/environments_screen.dart';
import '../../features/environments/variables_screen.dart';
import '../../features/explore/explore_api_screen.dart';
import '../../features/explore/explore_category_screen.dart';
import '../../features/explore/explore_screen.dart';
import '../../features/history/history_screen.dart';
import '../../features/home/edit_home_widgets_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/more/more_screen.dart';
import '../../features/network/network_speed_screen.dart';
import '../../features/search/search_screen.dart';
import '../../features/settings/data_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/settings/theme_screen.dart';
import '../../features/testing/testing_screen.dart';
import '../../features/welcome/welcome_screen.dart';
import '../../features/workspace/workspace_controller.dart';
import '../../features/workspace/workspace_screen.dart';
import 'routes.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

GoRouter buildRouter({required bool onboarded}) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: onboarded ? Routes.home : Routes.welcome,
    routes: <RouteBase>[
      GoRoute(
        path: Routes.welcome,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const WelcomeScreen()),
      ),
      GoRoute(
        path: Routes.workspace,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const WorkspaceScreen()),
      ),
      GoRoute(
        path: Routes.collections,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const CollectionsScreen()),
      ),
      GoRoute(
        path: Routes.editHomeWidgets,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const EditHomeWidgetsScreen()),
      ),
      GoRoute(
        path: Routes.networkSpeed,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const NetworkSpeedScreen()),
      ),
      GoRoute(
        path: Routes.devTools,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const DevToolsScreen()),
      ),
      GoRoute(
        path: Routes.data,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const DataScreen()),
      ),
      GoRoute(
        path: Routes.environments,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const EnvironmentsScreen()),
      ),
      GoRoute(
        path: Routes.newEnvironment,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const EnvironmentEditorScreen()),
      ),
      GoRoute(
        path: '/environments/:id',
        pageBuilder: (BuildContext c, GoRouterState s) => appPage<void>(
          state: s,
          child: VariablesScreen(environmentId: s.pathParameters['id']!),
        ),
        routes: <RouteBase>[
          GoRoute(
            path: 'edit',
            pageBuilder: (BuildContext c, GoRouterState s) => appPage<void>(
              state: s,
              child: EditEnvironmentLoader(
                id: s.pathParameters['id']!,
              ),
            ),
          ),
        ],
      ),
      GoRoute(
        path: Routes.history,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const HistoryScreen()),
      ),
      GoRoute(
        path: Routes.analytics,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const AnalyticsScreen()),
      ),
      GoRoute(
        path: Routes.testing,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const TestingScreen()),
      ),
      GoRoute(
        path: Routes.apiDocs,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const ApiDocsScreen()),
        routes: <RouteBase>[
          GoRoute(
            path: ':folderId',
            pageBuilder: (BuildContext c, GoRouterState s) => appPage<void>(
              state: s,
              child: DocViewScreen(folderId: s.pathParameters['folderId']!),
            ),
          ),
        ],
      ),
      GoRoute(
        path: Routes.settings,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const SettingsScreen()),
      ),
      GoRoute(
        path: Routes.settingsLook,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const LookSettingsScreen()),
      ),
      GoRoute(
        path: Routes.settingsRequests,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const RequestsSettingsScreen()),
      ),
      GoRoute(
        path: Routes.theme,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const ThemeScreen()),
      ),
      GoRoute(
        path: Routes.defaultHeaders,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const DefaultHeadersScreen()),
      ),
      GoRoute(
        path: Routes.about,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const AboutScreen()),
      ),
      GoRoute(
        path: Routes.privacy,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const PrivacyScreen()),
      ),
      GoRoute(
        path: Routes.permissions,
        pageBuilder: (BuildContext c, GoRouterState s) =>
            appPage<void>(state: s, child: const PermissionsScreen()),
      ),
      StatefulShellRoute(
        navigatorContainerBuilder:
            (
              BuildContext context,
              StatefulNavigationShell shell,
              List<Widget> children,
            ) => BranchStack(
              index: shell.currentIndex,
              onSelect: (int i) => onTabSelected(
                context,
                shell,
                i,
                searchPath: Routes.search,
              ),
              children: children,
            ),
        builder:
            (
              BuildContext context,
              GoRouterState state,
              StatefulNavigationShell shell,
            ) => Consumer(
              builder: (BuildContext context, WidgetRef ref, Widget? _) =>
                  NavShell(
                    index: shell.currentIndex,
                    tabCount: shell.route.branches.length,
                    onSelect: (int i) => onTabSelected(
                      context,
                      shell,
                      i,
                      searchPath: Routes.search,
                    ),
                    onAdd: () {
                      ref.read(workspaceProvider.notifier).openBlank();
                      context.push(Routes.workspace);
                    },
                    onAddLongPress: () => quickActions(context, ref),
                    child: shell,
                  ),
            ),
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: Routes.home,
                builder: (BuildContext c, GoRouterState s) =>
                    const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            preload: true,
            routes: <RouteBase>[
              GoRoute(
                path: Routes.explore,
                builder: (BuildContext c, GoRouterState s) => const WarmTab(
                  branch: 1,
                  delay: Duration(milliseconds: 300),
                  child: ExploreScreen(),
                ),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'category/:name',
                    pageBuilder: (BuildContext c, GoRouterState s) =>
                        appPage<void>(
                          state: s,
                          child: ExploreCategoryScreen(
                            category: Uri.decodeComponent(
                              s.pathParameters['name']!,
                            ),
                          ),
                        ),
                  ),
                  GoRoute(
                    path: 'api/:name',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (BuildContext c, GoRouterState s) =>
                        appPage<void>(
                          state: s,
                          child: ExploreApiScreen(
                            name: Uri.decodeComponent(
                              s.pathParameters['name']!,
                            ),
                          ),
                        ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            preload: true,
            routes: <RouteBase>[
              GoRoute(
                path: Routes.search,
                builder: (BuildContext c, GoRouterState s) => WarmTab(
                  branch: 2,
                  delay: const Duration(milliseconds: 600),
                  child: SearchScreen(
                    focusToken: s.uri.queryParameters['focus'],
                  ),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            preload: true,
            routes: <RouteBase>[
              GoRoute(
                path: Routes.more,
                builder: (BuildContext c, GoRouterState s) => const WarmTab(
                  branch: 3,
                  delay: Duration(milliseconds: 900),
                  child: MoreScreen(),
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
