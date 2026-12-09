import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/db/collections_repository.dart';
import '../../core/models/api_request.dart';
import '../../core/models/explore_api.dart';
import '../../core/models/folder.dart';
import '../../core/models/http_method.dart';
import '../../core/motion/motion.dart';
import '../../core/providers.dart';
import '../../core/routing/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/util/ids.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_icon_button.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/chips.dart';
import '../../core/widgets/fields.dart';
import '../../core/widgets/method_filter_sheet.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/states.dart';
import '../workspace/save_request_sheet.dart';
import '../workspace/workspace_controller.dart';
import 'explore_repository.dart';

/// Explore destination (Tab 2): offline bundled public API directory with
/// capability & HTTP `QUERY` method filters, expandable category chips, and
/// one-tap sample launch.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _search = TextEditingController();
  final FocusNode _focus = FocusNode();
  late final AnimationController _bodyAnim = AnimationController(
    vsync: this,
    duration: Motion.lensSwap,
    value: 1,
  );

  @override
  void initState() {
    super.initState();
    _search.text = ref.read(exploreFiltersProvider).query;
  }

  @override
  void dispose() {
    _bodyAnim.dispose();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _replayBodyTransition() {
    if (!mounted) return;
    if (Motion.levelOf(context) == MotionLevel.off) {
      _bodyAnim.value = 1;
      return;
    }
    _bodyAnim.forward(from: 0);
  }

  void _openSurprise(List<ExploreApi> pool) {
    if (pool.isEmpty) return;
    final ExploreApi pick = pool[math.Random().nextInt(pool.length)];
    AppHaptics.tick();
    context.push(Routes.exploreApi(pick.name));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ExploreFilters>(exploreFiltersProvider, (
      ExploreFilters? prev,
      ExploreFilters next,
    ) {
      if (prev == null) return;
      final bool chipsChanged =
          prev.httpsOnly != next.httpsOnly ||
          prev.auths.length != next.auths.length ||
          !prev.auths.containsAll(next.auths) ||
          prev.methods.length != next.methods.length ||
          !prev.methods.containsAll(next.methods) ||
          prev.category != next.category;
      if (chipsChanged) _replayBodyTransition();
    });

    final AsyncValue<List<ExploreApi>> apisAsync = ref.watch(
      exploreApisProvider,
    );
    final List<ExploreCategory> categories = ref.watch(
      exploreCategoriesProvider,
    );
    final ExploreFilters filters = ref.watch(exploreFiltersProvider);
    final Set<String> savedUrls = ref.watch(savedRequestUrlsProvider);
    final List<ExploreApi> all = apisAsync.value ?? const <ExploreApi>[];
    final List<ExploreApi> matches = <ExploreApi>[
      for (final ExploreApi api in all)
        if (filters.accepts(api, savedUrls: savedUrls)) api,
    ];
    final List<ExploreApi> readyPool = <ExploreApi>[
      for (final ExploreApi api in all)
        if (api.auth == ApiAuth.none && api.https) api,
    ];

    final Animation<double> bodyFade = CurvedAnimation(
      parent: _bodyAnim,
      curve: Motion.curveOf(context, Motion.decelerate),
    );
    final bool reducedMotion = Motion.levelOf(context) != MotionLevel.expressive;

    return Scaffold(
      backgroundColor: context.colors.surface,
      body: HeaderPage(
        scrollAway: true,
        header: AppHeader(
          title: 'Explore',
          actions: <Widget>[
            AppIconButton(
              icon: Icons.casino_outlined,
              semanticLabel: 'Open a random public API',
              onPressed: readyPool.isEmpty ? null : () => _openSurprise(readyPool),
            ),
          ],
        ),
        body: CustomScrollView(
          slivers: <Widget>[
            HeaderPage.searchGap(),
          HeaderSearchBar(
            child: SearchField(
              controller: _search,
              focusNode: _focus,
              inHeaderPill: true,
              hint: 'Search ${all.length} APIs, methods, tags',
              onChanged: (String v) =>
                  ref.read(exploreFiltersProvider.notifier).setQuery(v),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              Space.screen,
              0,
              Space.screen,
              Space.xs,
            ),
            sliver: SliverToBoxAdapter(
              child: _FilterRow(filters: filters),
            ),
          ),
          if (apisAsync.isLoading)
            const SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: Space.screen),
              sliver: SliverToBoxAdapter(
                child: Delayed(
                  child: Column(
                    children: <Widget>[
                      SkeletonRow(),
                      SkeletonRow(titleFactor: 0.45),
                      SkeletonRow(titleFactor: 0.72),
                    ],
                  ),
                ),
              ),
            )
          else
            SliverFadeTransition(
              opacity: bodyFade,
              sliver: AnimatedBuilder(
                animation: bodyFade,
                builder: (BuildContext _, Widget? sliver) => SliverPadding(
                  padding: EdgeInsets.only(
                    top: reducedMotion ? 0 : (1 - bodyFade.value) * 10,
                  ),
                  sliver: sliver,
                ),
                child: SliverMainAxisGroup(
                  slivers: <Widget>[
                    if (!filters.any) ...<Widget>[
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          Space.screen,
                          Space.section,
                          Space.screen,
                          Space.md,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: SectionHeader(
                            label: 'Browse categories',
                            note: '${categories.length} groups',
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.screen,
                        ),
                        sliver: SliverList.separated(
                          itemCount: categories.length,
                          separatorBuilder: (BuildContext _, int _) =>
                              const SizedBox(height: Space.sm),
                          itemBuilder: (BuildContext context, int i) {
                            final ExploreCategory cat = categories[i];
                            return _CategoryCard(category: cat);
                          },
                        ),
                      ),
                      const SliverToBoxAdapter(
                        child: SizedBox(height: Space.bottomSafe),
                      ),
                    ] else if (matches.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _NoResults(
                          filters: filters,
                          all: all,
                          savedUrls: savedUrls,
                          onClearQuery: _search.clear,
                        ),
                      )
                    else ...<Widget>[
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          Space.screen,
                          Space.lg,
                          Space.screen,
                          Space.sm,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: SectionHeader(
                            label: filters.category ?? 'Matching APIs',
                            note: '${matches.length} found',
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.screen,
                        ),
                        sliver: SliverList.separated(
                          itemCount: matches.length,
                          separatorBuilder: (BuildContext _, int _) =>
                              const SizedBox(height: Space.sm),
                          itemBuilder: (BuildContext context, int i) => ApiRow(
                            api: matches[i],
                            showCategory: filters.category == null,
                          ),
                        ),
                      ),
                      const SliverToBoxAdapter(
                        child: SizedBox(height: Space.bottomSafe),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
    );
  }
}

class _FilterRow extends ConsumerWidget {
  const _FilterRow({required this.filters});

  final ExploreFilters filters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ExploreFiltersController ctrl = ref.read(
      exploreFiltersProvider.notifier,
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: Space.sm,
        children: <Widget>[
          PillChip(
            label: 'HTTPS',
            selected: filters.httpsOnly,
            showCheck: true,
            onTap: ctrl.toggleHttps,
          ),
          for (final ApiAuth auth in ApiAuth.values)
            PillChip(
              label: auth.filterLabel,
              selected: filters.auths.contains(auth),
              showCheck: true,
              onTap: () => ctrl.toggleAuth(auth),
            ),
          MethodFilterChip(
            selectedMethods: filters.effectiveMethods,
            onTap: () async {
              final Set<HttpMethod>? picked = await showMethodFilterSheet(
                context,
                selected: filters.effectiveMethods,
              );
              if (picked != null) ctrl.setMethods(picked);
            },
          ),
          if (filters.hasChips)
            PillChip(
              label: 'Clear',
              icon: Icons.close_rounded,
              onTap: ctrl.clear,
            ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.category});

  final ExploreCategory category;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final int idx = category.name.hashCode.abs() % AppColors.catHues.length;
    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.lg,
        vertical: Space.md,
      ),
      onTap: () => context.push(Routes.exploreCategory(category.name)),
      child: Row(
        spacing: Space.md,
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.catContainer(idx),
              borderRadius: Radii.squircleR,
            ),
            child: Text(
              category.name.substring(0, 1).toUpperCase(),
              style: AppType.titleMedium.copyWith(color: c.cat(idx)),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: <Widget>[
                Text(
                  category.name,
                  style: AppType.titleMedium.copyWith(color: c.onSurface),
                ),
                Text(
                  '${category.total} APIs · ${category.noAuth} no auth',
                  style: AppType.bodySmall.copyWith(color: c.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            size: IconSpec.size,
            color: c.iconMuted,
          ),
        ],
      ),
    );
  }
}

class ApiRow extends ConsumerWidget {
  const ApiRow({required this.api, this.showCategory = true, super.key});

  final ExploreApi api;
  final bool showCategory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppColors c = context.colors;
    final bool saved = isSaved(ref, api);
    final ApiSample primarySample = api.samples.isNotEmpty
        ? api.samples.first
        : const ApiSample();
    final bool hasQuery = api.samples.any(
      (ApiSample s) => s.method == HttpMethod.query,
    );

    return AppCard(
      padding: const EdgeInsets.all(Space.md),
      onTap: () => context.push(Routes.exploreApi(api.name)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.sm,
        children: <Widget>[
          Row(
            spacing: Space.sm,
            children: <Widget>[
              MethodChip.auto(
                hasQuery
                    ? HttpMethod.query
                    : primarySample.method,
              ),
              Expanded(
                child: Text(
                  api.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.titleMedium.copyWith(color: c.onSurface),
                ),
              ),
              AppIconButton(
                icon: saved
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                semanticLabel: saved ? 'Saved in Folders' : 'Save API to Folders',
                filled: false,
                active: saved,
                size: 36,
                onPressed: () => addToCollection(context, ref, api),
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
                child: Text(
                  [
                    if (showCategory) api.category,
                    api.auth.filterLabel,
                    api.https ? 'HTTPS' : 'HTTP',
                    '${api.samples.length} sample${api.samples.length == 1 ? '' : 's'}',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.monoLabel.copyWith(color: c.onSurfaceMuted),
                ),
              ),
              AppButton(
                label: 'Try',
                compact: true,
                type: AppButtonType.secondary,
                onPressed: () => openAsRequest(context, ref, api),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NoResults extends ConsumerWidget {
  const _NoResults({
    required this.filters,
    required this.all,
    required this.savedUrls,
    required this.onClearQuery,
  });

  final ExploreFilters filters;
  final List<ExploreApi> all;
  final Set<String> savedUrls;
  final VoidCallback onClearQuery;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ExploreFiltersController ctrl = ref.read(
      exploreFiltersProvider.notifier,
    );
    return EmptyState(
      icon: Icons.travel_explore_rounded,
      title: 'No matching APIs',
      message: filters.query.isNotEmpty
          ? 'Nothing matched "${filters.query}" with the active filters.'
          : 'No APIs match the current filter combination.',
      primaryLabel: 'Reset filters',
      onPrimary: () {
        onClearQuery();
        ctrl.clear();
      },
    );
  }
}

bool isSaved(WidgetRef ref, ExploreApi api) {
  final String url = requestFrom(api).url;
  return (ref.watch(requestsProvider).value ?? const <ApiRequest>[]).any(
    (ApiRequest r) => r.url == url,
  );
}

Future<void> addToCollection(
  BuildContext context,
  WidgetRef ref,
  ExploreApi api,
) async {
  final CollectionsRepository repository = ref.read(
    collectionsRepositoryProvider,
  );
  final List<Folder> folders =
      ref.read(foldersProvider).value ?? const <Folder>[];
  Folder? folder = folders
      .where((Folder f) => f.parentId == null && f.name == api.name)
      .firstOrNull;
  if (folder == null) {
    folder = Folder(id: newId(), name: api.name, order: folders.length);
    await repository.saveFolder(folder);
  }

  final List<ApiSample> samples = api.samples.isEmpty
      ? const <ApiSample>[ApiSample()]
      : api.samples;
  int order = (ref.read(requestsProvider).value ?? const <ApiRequest>[])
      .where((ApiRequest r) => r.folderId == folder!.id)
      .length;
  final List<ApiRequest> saved = <ApiRequest>[];
  for (final ApiSample sample in samples) {
    final ApiRequest request = requestFrom(
      api,
      sample: sample,
    ).copyWith(folderId: folder.id, order: order++);
    await repository.saveRequest(request);
    saved.add(request);
  }
  AppHaptics.confirm();

  if (!context.mounted) return;
  final String what = saved.length == 1
      ? '${api.name} added to Folders'
      : '${api.name} added to Folders with ${saved.length} requests';
  if (saved.length > 1) {
    AppSnackbar.info(context, what);
    return;
  }
  AppSnackbar.action(
    context,
    message: what,
    label: 'Change',
    onAction: () async {
      final SaveTarget? target = await showSaveRequestSheet(
        context,
        ref,
        request: saved.first,
      );
      if (target == null) return;
      await repository.saveRequest(
        saved.first.copyWith(name: target.name, folderId: target.folderId),
      );
    },
  );
}

void openAsRequest(
  BuildContext context,
  WidgetRef ref,
  ExploreApi api, {
  ApiSample? sample,
}) {
  ref
      .read(workspaceProvider.notifier)
      .openDraft(requestFrom(api, sample: sample));
  context.push(Routes.workspace);
}
