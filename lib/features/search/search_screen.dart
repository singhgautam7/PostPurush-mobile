import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/api_request.dart';
import '../../core/models/explore_api.dart';
import '../../core/models/folder.dart';
import '../../core/models/history_entry.dart';
import '../../core/motion/motion.dart';
import '../../core/providers.dart';
import '../../core/routing/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/util/format.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/chips.dart';
import '../../core/widgets/fields.dart';
import '../explore/explore_repository.dart';
import '../explore/explore_screen.dart';
import '../history/history_screen.dart';
import '../workspace/workspace_controller.dart';

enum _Scope { requests, history, apis }

/// Board 1.3. One query covers saved requests, history and the Explore
/// catalogue, with a count on each segment.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({this.focusToken, super.key});

  final String? focusToken;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _query = TextEditingController();
  final FocusNode _focus = FocusNode();
  _Scope _scope = _Scope.requests;

  @override
  void didUpdateWidget(SearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusToken != null &&
        widget.focusToken != oldWidget.focusToken) {
      _focus.requestFocus();
    }
  }

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final String q = _query.text.trim().toLowerCase();

    final List<ApiRequest> requests = <ApiRequest>[
      for (final ApiRequest r
          in ref.watch(requestsProvider).value ?? const <ApiRequest>[])
        if (q.isEmpty ||
            r.name.toLowerCase().contains(q) ||
            r.url.toLowerCase().contains(q))
          r,
    ];
    final List<HistoryEntry> history = <HistoryEntry>[
      for (final HistoryEntry e
          in ref.watch(historyProvider).value ?? const <HistoryEntry>[])
        if (q.isEmpty ||
            e.name.toLowerCase().contains(q) ||
            e.path.toLowerCase().contains(q) ||
            e.host.toLowerCase().contains(q))
          e,
    ];
    final List<ExploreApi> apis = <ExploreApi>[
      for (final ExploreApi api
          in ref.watch(exploreApisProvider).value ?? const <ExploreApi>[])
        if (q.isNotEmpty && api.matches(q)) api,
    ];

    final Map<String, String> folderNames = <String, String>{
      for (final Folder f
          in ref.watch(foldersProvider).value ?? const <Folder>[])
        f.id: f.name,
    };

    return Scaffold(
      backgroundColor: c.surface,
      body: HeaderPage(
        scrollAway: true,
        header: const AppHeader(title: 'Search'),
        body: CustomScrollView(
          slivers: <Widget>[
            HeaderPage.searchGap(),
            HeaderSearchBar(
              child: SearchField(
                controller: _query,
                focusNode: _focus,
                inHeaderPill: true,
                hint: 'Search requests, history and APIs',
                onChanged: (_) => setState(() {}),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                Space.screen,
                0,
                Space.screen,
                Space.md,
              ),
              sliver: SliverToBoxAdapter(
                child: SegmentedToggle<_Scope>(
                  options: const <(_Scope, String)>[
                    (_Scope.requests, 'Requests'),
                    (_Scope.history, 'History'),
                    (_Scope.apis, 'APIs'),
                  ],
                  badges: <Object?, String>{
                    _Scope.requests: '${requests.length}',
                    _Scope.history: '${history.length}',
                    _Scope.apis: '${apis.length}',
                  },
                  selected: _scope,
                  onChanged: (_Scope value) => setState(() => _scope = value),
                ),
              ),
            ),
            ..._resultsSlivers(q, requests, history, apis, folderNames, c),
            const SliverToBoxAdapter(child: SizedBox(height: Space.bottomSafe)),
          ],
        ),
      ),
    );
  }

  List<Widget> _resultsSlivers(
    String q,
    List<ApiRequest> requests,
    List<HistoryEntry> history,
    List<ExploreApi> apis,
    Map<String, String> folderNames,
    AppColors c,
  ) {
    switch (_scope) {
      case _Scope.requests:
        if (requests.isEmpty) {
          return <Widget>[
            SliverFillRemaining(
              hasScrollBody: false,
              child: _Hint(
                text: q.isEmpty
                    ? 'Your saved requests show up here.'
                    : 'No saved request matches "$q".',
              ),
            ),
          ];
        }
        return <Widget>[
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: Space.screen),
            sliver: SliverRowGroup(
              itemCount: requests.length,
              itemBuilder: (BuildContext context, int i) {
                final ApiRequest r = requests[i];
                return Pressable(
                  kind: PressKind.row,
                  onTap: () {
                    ref.read(workspaceProvider.notifier).open(r);
                    context.push(Routes.workspace);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.lg,
                      vertical: Space.md,
                    ),
                    child: Row(
                      spacing: Space.md,
                      children: <Widget>[
                        MethodChip(r.method),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 3,
                            children: <Widget>[
                              Text(
                                r.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.titleMedium.copyWith(
                                  color: c.onSurface,
                                ),
                              ),
                              _Highlighted(
                                text: Fmt.bareUrl(r.url),
                                query: q,
                              ),
                              if (r.folderId != null)
                                Text(
                                  folderNames[r.folderId] ?? 'Deleted folder',
                                  style: AppType.monoLabel.copyWith(
                                    color: c.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ];
      case _Scope.history:
        if (history.isEmpty) {
          return <Widget>[
            SliverFillRemaining(
              hasScrollBody: false,
              child: _Hint(
                text: q.isEmpty
                    ? 'Everything you send shows up here.'
                    : 'Nothing in history matches "$q".',
              ),
            ),
          ];
        }
        return <Widget>[
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: Space.screen),
            sliver: SliverRowGroup(
              itemCount: history.length,
              itemBuilder: (BuildContext context, int i) => HistoryRow(
                entry: history[i],
                onTap: () {
                  ref
                      .read(workspaceProvider.notifier)
                      .openFromHistory(history[i]);
                  context.push(Routes.workspace);
                },
              ),
            ),
          ),
        ];
      case _Scope.apis:
        if (q.isEmpty) {
          return const <Widget>[
            SliverFillRemaining(
              hasScrollBody: false,
              child: _Hint(
                text: 'Type to search the bundled catalogue of public APIs.',
              ),
            ),
          ];
        }
        if (apis.isEmpty) {
          return <Widget>[
            SliverFillRemaining(
              hasScrollBody: false,
              child: _Hint(text: 'No API matches "$q".'),
            ),
          ];
        }
        return <Widget>[
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: Space.screen),
            sliver: SliverRowGroup(
              itemCount: apis.length,
              itemBuilder: (BuildContext context, int i) =>
                  ApiRow(api: apis[i]),
            ),
          ),
        ];
    }
  }
}

/// A match tinted the way the board tints it: `primaryContainer` behind the run
/// that matched.
class _Highlighted extends StatelessWidget {
  const _Highlighted({required this.text, required this.query});

  final String text;
  final String query;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final TextStyle base = AppType.monoTabular.copyWith(
      fontSize: 12,
      color: c.onSurfaceVariant,
    );
    if (query.isEmpty) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: base,
      );
    }
    final String lower = text.toLowerCase();
    final List<InlineSpan> spans = <InlineSpan>[];
    int at = 0;
    while (true) {
      final int found = lower.indexOf(query, at);
      if (found < 0) {
        spans.add(TextSpan(text: text.substring(at)));
        break;
      }
      if (found > at) spans.add(TextSpan(text: text.substring(at, found)));
      spans.add(
        TextSpan(
          text: text.substring(found, found + query.length),
          style: base.copyWith(
            color: c.onPrimaryContainer,
            backgroundColor: c.primaryContainer,
          ),
        ),
      );
      at = found + query.length;
    }
    return Text.rich(
      TextSpan(children: spans, style: base),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      Space.screen,
      Space.sm,
      Space.screen,
      Space.bottomSafe,
    ),
    child: Text(
      text,
      style: AppType.body.copyWith(color: context.colors.onSurfaceVariant),
    ),
  );
}
