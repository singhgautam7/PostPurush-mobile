import 'package:flutter/material.dart';

import '../../core/models/api_response.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/util/format.dart';
import '../../core/widgets/app_icon_button.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/chips.dart';
import '../../core/widgets/code_view.dart';
import '../../core/widgets/fields.dart';
import '../../core/widgets/states.dart';
import 'workspace_controller.dart';

enum _Tab { body, headers, cookies }

enum _BodyView { pretty, raw, preview }

/// Board 2.4 and 2.5. The dock grows into this: a bottom sheet with a status
/// header that keeps Send within reach, three tabs, and a body that folds node
/// by node.
///
/// It is one scroll view, driven by the controller a `DraggableScrollableSheet`
/// hands down. That is what makes the drag and the body scroll a single
/// gesture: pulling up when the body is at its top raises the sheet, and once
/// it is full the same drag scrolls the body.
class ResponseSheet extends StatefulWidget {
  const ResponseSheet({
    required this.response,
    required this.scrollController,
    required this.stop,
    required this.onStopChanged,
    required this.onResend,
    super.key,
  });

  final ApiResponse response;

  /// From the enclosing `DraggableScrollableSheet`.
  final ScrollController scrollController;

  final DockStop stop;
  final ValueChanged<DockStop> onStopChanged;
  final VoidCallback onResend;

  @override
  State<ResponseSheet> createState() => _ResponseSheetState();
}

class _ResponseSheetState extends State<ResponseSheet> {
  _Tab _tab = _Tab.body;
  _BodyView _view = _BodyView.pretty;
  bool _wrap = false;
  final TextEditingController _find = TextEditingController();
  final FocusNode _findFocus = FocusNode();
  bool _finding = false;
  int _matchCount = 0;
  int _activeMatch = 0;

  @override
  void didUpdateWidget(ResponseSheet old) {
    super.didUpdateWidget(old);
    if (old.response != widget.response) {
      _tab = _Tab.body;
      _view = _BodyView.pretty;
      _find.clear();
      _findFocus.unfocus();
      _finding = false;
      _matchCount = 0;
      _activeMatch = 0;
    }
  }

  @override
  void dispose() {
    _find.dispose();
    _findFocus.dispose();
    super.dispose();
  }

  void _stepMatch(int delta) {
    if (_matchCount <= 0) return;
    setState(() {
      _activeMatch = (_activeMatch + delta + _matchCount) % _matchCount;
    });
  }

  void _toggleFind() {
    setState(() {
      _finding = !_finding;
      if (!_finding) {
        _find.clear();
        _findFocus.unfocus();
        _matchCount = 0;
        _activeMatch = 0;
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _finding) _findFocus.requestFocus();
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final ApiResponse response = widget.response;
    final bool full = widget.stop == DockStop.full;
    final double bottomSafe = MediaQuery.paddingOf(context).bottom;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: full ? null : Radii.sheetR,
        border: Border(top: BorderSide(color: c.outline)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: c.shadow,
            blurRadius: Elevations.navPillBlur,
            offset: const Offset(0, -Elevations.navPill),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: full ? BorderRadius.zero : Radii.sheetR,
        child: CustomScrollView(
          controller: widget.scrollController,
          slivers: <Widget>[
            SliverToBoxAdapter(child: _chrome(response, full: full)),
            ..._content(response),
            SliverToBoxAdapter(child: SizedBox(height: Space.screen + bottomSafe)),
          ],
        ),
      ),
    );
  }

  Widget _chrome(ApiResponse response, {required bool full}) {
    final AppColors c = context.colors;
    final bool showSearch = _tab == _Tab.body && _finding;
    final String query = _find.text.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: Space.row, bottom: Space.sm),
          child: Center(
            child: Container(
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                color: c.onSurfaceVariant,
                borderRadius: Radii.fullR,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.screen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _Header(
                response: response,
                full: full,
                onResend: widget.onResend,
                onToggleSize: () =>
                    widget.onStopChanged(full ? DockStop.half : DockStop.full),
              ),
              const SizedBox(height: 14),
              SegmentedToggle<_Tab>(
                options: const <(_Tab, String)>[
                  (_Tab.body, 'Body'),
                  (_Tab.headers, 'Headers'),
                  (_Tab.cookies, 'Cookies'),
                ],
                badges: <Object?, String>{
                  _Tab.headers: '${response.headers.length}',
                  _Tab.cookies: '${response.cookies.length}',
                },
                selected: _tab,
                onChanged: (_Tab value) => setState(() => _tab = value),
              ),
              if (_tab == _Tab.body) ...<Widget>[
                const SizedBox(height: 14),
                _bodyControls(response),
              ],
              ExpandCollapse(
                expanded: showSearch,
                child: Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: _BodySearchBar(
                    controller: _find,
                    focusNode: _findFocus,
                    query: query,
                    activeMatch: _activeMatch,
                    matchCount: _matchCount,
                    onChanged: (_) => setState(() => _activeMatch = 0),
                    onSubmitted: (_) => _stepMatch(1),
                    onPrev: () => _stepMatch(-1),
                    onNext: () => _stepMatch(1),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
      ],
    );
  }

  Widget _bodyControls(ApiResponse response) {
    final bool json = response.isJson;
    final bool preview = !json && _view == _BodyView.preview;
    return Row(
      spacing: Space.sm,
      children: <Widget>[
        if (json)
          PillChip(
            label: 'Pretty',
            selected: _view == _BodyView.pretty,
            onTap: () => setState(() {
              _view = _BodyView.pretty;
              _activeMatch = 0;
            }),
          ),
        PillChip(
          label: 'Raw',
          selected: _view == _BodyView.raw || !json,
          onTap: () => setState(() {
            _view = _BodyView.raw;
            _activeMatch = 0;
          }),
        ),
        if (!json && response.body.isNotEmpty)
          PillChip(
            label: 'Preview',
            selected: _view == _BodyView.preview,
            onTap: () => setState(() {
              _view = _BodyView.preview;
              _activeMatch = 0;
            }),
          ),
        const Spacer(),
        if (!preview)
          AppIconButton(
            icon: Icons.wrap_text_rounded,
            onPressed: () => setState(() => _wrap = !_wrap),
            semanticLabel: _wrap ? 'Stop wrapping lines' : 'Wrap long lines',
            filled: false,
            active: _wrap,
            size: IconSpec.navTarget,
          ),
        AppIconButton(
          icon: Icons.search_rounded,
          onPressed: _toggleFind,
          semanticLabel: 'Find in body',
          filled: false,
          active: _finding,
          size: IconSpec.navTarget,
        ),
        AppIconButton(
          icon: Icons.content_copy_rounded,
          onPressed: () async {
            await copyToClipboard(response.body);
            if (mounted) AppSnackbar.info(context, 'Response copied');
          },
          semanticLabel: 'Copy the response body',
          filled: false,
          size: IconSpec.navTarget,
        ),
      ],
    );
  }

  List<Widget> _content(ApiResponse response) {
    final AppColors c = context.colors;
    const EdgeInsets margin = EdgeInsets.symmetric(horizontal: Space.screen);

    switch (_tab) {
      case _Tab.body:
        if (response.body.isEmpty) {
          return <Widget>[
            SliverToBoxAdapter(
              child: _Note(
                text: response.statusCode == 204
                    ? 'No content, which is what a 204 means.'
                    : 'The response had no body.',
              ),
            ),
          ];
        }
        final String source = _view == _BodyView.pretty && response.isJson
            ? response.pretty
            : response.body;
        final String query = _finding ? _find.text.trim() : '';
        final bool wrapped = _wrap || _view == _BodyView.preview;
        return <Widget>[
          SliverPadding(
            padding: margin,
            sliver: DecoratedSliver(
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: Radii.cardR,
                border: Border.all(color: c.outline),
              ),
              sliver: SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  0,
                  Space.md,
                  wrapped ? Space.lg : 0,
                  Space.md,
                ),
                sliver: SliverCodeView(
                  source: source,
                  wrap: wrapped,
                  foldable: _view == _BodyView.pretty && response.isJson,
                  // Raw is the bytes as they arrived: no re-indenting, no
                  // colouring, no folds. Otherwise it looked like Pretty.
                  raw: _view == _BodyView.raw,
                  searchQuery: query,
                  activeMatchIndex: _activeMatch,
                  verticalController: widget.scrollController,
                  onMatchCountChanged: (int count) {
                    if (!mounted) return;
                    setState(() {
                      _matchCount = count;
                      if (count == 0) {
                        _activeMatch = 0;
                      } else if (_activeMatch >= count) {
                        _activeMatch = count - 1;
                      }
                    });
                  },
                ),
              ),
            ),
          ),
        ];

      case _Tab.headers:
        if (response.headers.isEmpty) {
          return const <Widget>[
            SliverToBoxAdapter(child: _Note(text: 'No headers came back.')),
          ];
        }
        final List<String> names = response.headers.keys.toList()..sort();
        return <Widget>[
          SliverPadding(
            padding: margin,
            sliver: SliverToBoxAdapter(
              child: RowGroup(
                onSurface: true,
                children: <Widget>[
                  for (final String name in names)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.lg,
                        vertical: Space.row,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: <Widget>[
                          Text(
                            name,
                            style: AppType.monoTabular.copyWith(
                              color: c.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            response.headers[name]!,
                            style: AppType.monoTabular.copyWith(
                              color: c.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ];

      case _Tab.cookies:
        final List<String> cookies = response.cookies;
        if (cookies.isEmpty) {
          return const <Widget>[
            SliverToBoxAdapter(child: _Note(text: 'No cookies were set.')),
          ];
        }
        return <Widget>[
          SliverPadding(
            padding: margin,
            sliver: SliverToBoxAdapter(
              child: RowGroup(
                onSurface: true,
                children: <Widget>[
                  for (final String cookie in cookies)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.lg,
                        vertical: Space.md,
                      ),
                      child: Text(
                        cookie,
                        style: AppType.monoTabular.copyWith(color: c.onSurface),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ];
    }
  }

}

class _BodySearchBar extends StatelessWidget {
  const _BodySearchBar({
    required this.controller,
    required this.focusNode,
    required this.query,
    required this.activeMatch,
    required this.matchCount,
    required this.onChanged,
    required this.onSubmitted,
    required this.onPrev,
    required this.onNext,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String query;
  final int activeMatch;
  final int matchCount;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final bool hasQuery = query.isNotEmpty;
    final bool hasMatches = matchCount > 0;
    final String countText = hasMatches
        ? '${activeMatch + 1}/$matchCount'
        : '0/0';

    return Row(
      spacing: Space.xs,
      children: <Widget>[
        Expanded(
          child: SearchField(
            controller: controller,
            focusNode: focusNode,
            hint: 'Find in body',
            onChanged: onChanged,
            onSubmitted: onSubmitted,
          ),
        ),
        if (hasQuery)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.xs),
            child: Text(
              countText,
              style: AppType.monoLabelStrong.copyWith(
                color: hasMatches ? c.onSurfaceVariant : c.danger,
              ),
            ),
          ),
        AppIconButton(
          icon: Icons.keyboard_arrow_up_rounded,
          onPressed: hasMatches ? onPrev : null,
          semanticLabel: 'Previous match',
          filled: false,
          size: IconSpec.navTarget,
        ),
        AppIconButton(
          icon: Icons.keyboard_arrow_down_rounded,
          onPressed: hasMatches ? onNext : null,
          semanticLabel: 'Next match',
          filled: false,
          size: IconSpec.navTarget,
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.response,
    required this.full,
    required this.onResend,
    required this.onToggleSize,
  });

  final ApiResponse response;
  final bool full;
  final VoidCallback onResend;
  final VoidCallback onToggleSize;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Row(
      spacing: Space.sm,
      children: <Widget>[
        StatusChip.of(response),
        Expanded(
          child: Text(
            '${Fmt.duration(response.durationMs)} · '
            '${Fmt.bytes(response.sizeBytes)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.monoTabular.copyWith(color: c.onSurfaceVariant),
          ),
        ),
        AppIconButton(
          icon: Icons.refresh_rounded,
          onPressed: onResend,
          semanticLabel: 'Send again',
        ),
        AppIconButton(
          icon: full
              ? Icons.close_fullscreen_rounded
              : Icons.open_in_full_rounded,
          onPressed: onToggleSize,
          semanticLabel: full ? 'Shrink the response' : 'Expand the response',
        ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      Space.screen,
      Space.sm,
      Space.screen,
      Space.screen,
    ),
    child: Text(
      text,
      style: AppType.body.copyWith(color: context.colors.onSurfaceVariant),
    ),
  );
}

/// The skeleton the response area shows only if a send runs long enough to
/// warrant one.
class ResponseSkeleton extends StatelessWidget {
  const ResponseSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const Delayed(
    child: RowGroup(
      children: <Widget>[
        SkeletonRow(),
        SkeletonRow(titleFactor: 0.45, subtitleFactor: 0.7),
      ],
    ),
  );
}
