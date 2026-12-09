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

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _showAllCategories = false;

  static const int _collapsedCategories = 7;

  @override
  void initState() {
    super.initState();
    _search.text = ref.read(exploreFiltersProvider).query;
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _openSurprise(List<ExploreApi> pool) {
    if (pool.isEmpty) return;
    final ExploreApi pick = pool[math.Random().nextInt(pool.length)];
    AppHaptics.tick();
    context.push(Routes.exploreApi(pick.name));
  }

  @override
  Widget build(BuildContext context) {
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
    final List<ExploreApi> queryShowcase = <ExploreApi>[
      for (final ExploreApi api in all)
        if (api.samples.any((ApiSample s) => s.method == HttpMethod.query)) api,
    ];

    final List<ExploreCategory> visibleCategories = _showAllCategories
        ? categories
        : categories.take(_collapsedCategories).toList(growable: false);

    return Scaffold(
      backgroundColor: context.colors.surface,
      body: HeaderPage(
        scrollAway: true,
        header: AppHeader(
          title: 'Explore',
          subtitle: '${all.length} public APIs offline',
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
              child: _FilterChipsSection(
                filters: filters,
                categories: categories,
                visibleCategories: visibleCategories,
                showAllCategories: _showAllCategories,
                onToggleShowAllCategories: () => setState(
                  () => _showAllCategories = !_showAllCategories,
                ),
              ),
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
          else if (!filters.any) ...<Widget>[
            if (queryShowcase.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  Space.screen,
                  Space.lg,
                  Space.screen,
                  0,
                ),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: Space.md,
                    children: <Widget>[
                      SectionHeader(
                        label: 'HTTP QUERY & Sandboxes',
                        note: '${queryShowcase.length} ready',
                        accent: true,
                        trailing: AppButton(
                          label: 'Filter QUERY',
                          compact: true,
                          type: AppButtonType.text,
                          onPressed: () => ref
                              .read(exploreFiltersProvider.notifier)
                              .toggleQueryMethod(),
                        ),
                      ),
                      _SpotlightCarousel(apis: queryShowcase.take(5).toList()),
                    ],
                  ),
                ),
              ),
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
              padding: const EdgeInsets.symmetric(horizontal: Space.screen),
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
              padding: const EdgeInsets.symmetric(horizontal: Space.screen),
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
    );
  }
}

class _FilterChipsSection extends ConsumerWidget {
  const _FilterChipsSection({
    required this.filters,
    required this.categories,
    required this.visibleCategories,
    required this.showAllCategories,
    required this.onToggleShowAllCategories,
  });

  final ExploreFilters filters;
  final List<ExploreCategory> categories;
  final List<ExploreCategory> visibleCategories;
  final bool showAllCategories;
  final VoidCallback onToggleShowAllCategories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ExploreFiltersController ctrl = ref.read(
      exploreFiltersProvider.notifier,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.sm,
      children: <Widget>[
        Wrap(
          spacing: Space.sm,
          runSpacing: PillChip.runSpacing,
          children: <Widget>[
            PillChip(
              label: 'Ready to try',
              selected: filters.readyOnly,
              showCheck: true,
              onTap: ctrl.toggleReady,
            ),
            PillChip(
              label: 'QUERY',
              selected: filters.queryMethodOnly,
              showCheck: true,
              onTap: ctrl.toggleQueryMethod,
            ),
            PillChip(
              label: 'Write',
              selected: filters.writesOnly,
              showCheck: true,
              onTap: ctrl.toggleWrites,
            ),
            PillChip(
              label: 'No auth',
              selected: filters.auths.contains(ApiAuth.none),
              showCheck: true,
              onTap: () => ctrl.toggleAuth(ApiAuth.none),
            ),
            PillChip(
              label: 'API key',
              selected: filters.auths.contains(ApiAuth.apiKey),
              showCheck: true,
              onTap: () => ctrl.toggleAuth(ApiAuth.apiKey),
            ),
            PillChip(
              label: 'OAuth',
              selected: filters.auths.contains(ApiAuth.oauth),
              showCheck: true,
              onTap: () => ctrl.toggleAuth(ApiAuth.oauth),
            ),
            PillChip(
              label: 'HTTPS',
              selected: filters.httpsOnly,
              showCheck: true,
              onTap: ctrl.toggleHttps,
            ),
            PillChip(
              label: 'Saved',
              selected: filters.savedOnly,
              showCheck: true,
              onTap: ctrl.toggleSaved,
            ),
            if (filters.hasChips)
              PillChip(
                label: 'Clear filters',
                icon: Icons.close_rounded,
                onTap: ctrl.clear,
              ),
          ],
        ),
        if (categories.isNotEmpty) ...<Widget>[
          Wrap(
            spacing: Space.sm,
            runSpacing: PillChip.runSpacing,
            children: <Widget>[
              for (final ExploreCategory cat in visibleCategories)
                PillChip(
                  label: cat.name,
                  count: cat.total,
                  selected: filters.category == cat.name,
                  onTap: () => ctrl.toggleCategory(cat.name),
                ),
            ],
          ),
          if (categories.length > _ExploreScreenState._collapsedCategories)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: showAllCategories
                    ? 'Show fewer'
                    : 'Show all (${categories.length})',
                compact: true,
                type: AppButtonType.text,
                padding: EdgeInsets.zero,
                onPressed: onToggleShowAllCategories,
              ),
            ),
        ],
      ],
    );
  }
}

class _SpotlightCarousel extends ConsumerWidget {
  const _SpotlightCarousel({required this.apis});

  final List<ExploreApi> apis;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppColors c = context.colors;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.md,
          children: <Widget>[
            for (final ExploreApi api in apis)
              Builder(
                builder: (BuildContext context) {
                  final ApiSample querySample = api.samples.firstWhere(
                    (ApiSample s) => s.method == HttpMethod.query,
                    orElse: () => api.samples.first,
                  );
                  return SizedBox(
                    width: 248,
                    child: AppCard(
                      onTap: () => openAsRequest(
                        context,
                        ref,
                        api,
                        sample: querySample,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            spacing: Space.sm,
                            children: <Widget>[
                              MethodChip.auto(querySample.method),
                              Expanded(
                                child: Text(
                                  api.category,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.monoLabel.copyWith(
                                    color: c.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: Space.sm),
                          Text(
                            api.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.titleMedium.copyWith(
                              color: c.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Expanded(
                            child: Text(
                              querySample.description.isNotEmpty
                                  ? querySample.description
                                  : api.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.bodySmall.copyWith(
                                color: c.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(height: Space.sm),
                          Text(
                            'Try sample ->',
                            style: AppType.label.copyWith(
                              color: c.accent,
                              fontWeight: FontWeight.w600,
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
  final NavigatorState root = Navigator.of(context, rootNavigator: true);
  while (root.canPop()) {
    root.pop();
  }
  context.push(Routes.workspace);
}
