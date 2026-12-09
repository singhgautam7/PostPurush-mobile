import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/explore_api.dart';
import '../../core/models/http_method.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/chips.dart';
import '../../core/widgets/method_filter_sheet.dart';
import '../../core/widgets/states.dart';
import 'explore_repository.dart';
import 'explore_screen.dart';

class ExploreCategoryScreen extends ConsumerStatefulWidget {
  const ExploreCategoryScreen({required this.category, super.key});

  final String category;

  @override
  ConsumerState<ExploreCategoryScreen> createState() =>
      _ExploreCategoryScreenState();
}

class _ExploreCategoryScreenState extends ConsumerState<ExploreCategoryScreen> {
  @override
  Widget build(BuildContext context) {
    final List<ExploreApi> all =
        ref.watch(exploreApisProvider).value ?? const <ExploreApi>[];
    final List<ExploreApi> inCategory = <ExploreApi>[
      for (final ExploreApi a in all)
        if (a.category == widget.category) a,
    ];
    final ExploreFilters filters = ref.watch(exploreFiltersProvider);
    final Set<String> savedUrls = ref.watch(savedRequestUrlsProvider);
    final List<ExploreApi> apis = <ExploreApi>[
      for (final ExploreApi api in inCategory)
        if (filters.without(dropCategory: true).accepts(api, savedUrls: savedUrls))
          api,
    ];

    return PageScaffold(
      title: widget.category,
      subtitle: filters.without(dropCategory: true).any
          ? '${apis.length} of ${inCategory.length}'
          : '${inCategory.length} public APIs',
      above: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.screen,
          0,
          Space.screen,
          Space.sm,
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: Space.sm,
            children: <Widget>[
              PillChip(
                label: 'HTTPS',
                selected: filters.httpsOnly,
                showCheck: true,
                onTap: () =>
                    ref.read(exploreFiltersProvider.notifier).toggleHttps(),
              ),
              for (final ApiAuth auth in ApiAuth.values)
                PillChip(
                  label: auth.filterLabel,
                  selected: filters.auths.contains(auth),
                  showCheck: true,
                  onTap: () => ref
                      .read(exploreFiltersProvider.notifier)
                      .toggleAuth(auth),
                ),
              MethodFilterChip(
                selectedMethods: filters.effectiveMethods,
                onTap: () async {
                  final Set<HttpMethod>? picked = await showMethodFilterSheet(
                    context,
                    selected: filters.effectiveMethods,
                  );
                  if (picked != null) {
                    ref
                        .read(exploreFiltersProvider.notifier)
                        .setMethods(picked);
                  }
                },
              ),
              if (filters.hasChips)
                PillChip(
                  label: 'Clear',
                  icon: Icons.close_rounded,
                  onTap: () =>
                      ref.read(exploreFiltersProvider.notifier).clear(),
                ),
            ],
          ),
        ),
      ),
      children: apis.isEmpty
          ? <Widget>[
              EmptyState(
                icon: Icons.filter_list_off_rounded,
                title: 'None of these match',
                message: 'Clear filters to see all ${inCategory.length} APIs here.',
                primaryLabel: 'Clear filters',
                onPrimary: () =>
                    ref.read(exploreFiltersProvider.notifier).clear(),
              ),
            ]
          : <Widget>[
              for (int i = 0; i < apis.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(height: Space.sm),
                ApiRow(api: apis[i], showCategory: false),
              ],
            ],
    );
  }
}
