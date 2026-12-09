import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_icon_button.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/section_header.dart';
import 'home_widgets_config.dart';

class _EditorRow {
  _EditorRow({required this.pref, required this.group});

  HomeWidgetPreference pref;
  bool group;
}

/// Kuber-style Home widget customizer: reorder enabled widgets under
/// `On your Home`, toggle to move between groups after a 220 ms delay, and
/// commit cleanly via sticky `Save changes` button (Part L12).
class EditHomeWidgetsScreen extends ConsumerStatefulWidget {
  const EditHomeWidgetsScreen({super.key});

  @override
  ConsumerState<EditHomeWidgetsScreen> createState() =>
      _EditHomeWidgetsScreenState();
}

class _EditHomeWidgetsScreenState extends ConsumerState<EditHomeWidgetsScreen> {
  late List<_EditorRow> _rows = _buildRows(ref.read(homeWidgetsProvider));
  late final String _initialKey = _signature(_rows);
  final Set<HomeWidgetId> _justMoved = <HomeWidgetId>{};

  static List<_EditorRow> _buildRows(List<HomeWidgetPreference> prefs) {
    final List<_EditorRow> out = <_EditorRow>[
      for (final HomeWidgetPreference p in prefs)
        _EditorRow(pref: p, group: p.enabled),
    ];
    return _sortedByGroup(out);
  }

  static List<_EditorRow> _sortedByGroup(List<_EditorRow> rows) => <_EditorRow>[
    ...rows.where((_EditorRow r) => r.group),
    ...rows.where((_EditorRow r) => !r.group),
  ];

  String _signature(List<_EditorRow> list) => list
      .map((_EditorRow r) => '${r.pref.id.id}:${r.pref.enabled}')
      .join(',');

  bool get _dirty => _signature(_rows) != _initialKey;

  void _toggle(_EditorRow row, bool enabled) {
    if (!enabled &&
        _rows.where((_EditorRow r) => r.pref.enabled).length <= 1) {
      AppHaptics.reject();
      AppSnackbar.info(context, 'Keep at least one widget on Home.');
      return;
    }
    AppHaptics.tick();
    setState(() => row.pref = row.pref.copyWith(enabled: enabled));
    Future<void>.delayed(const Duration(milliseconds: 220), () {
      if (!mounted || row.group == row.pref.enabled) return;
      setState(() {
        row.group = row.pref.enabled;
        _justMoved.add(row.pref.id);
        _rows = _sortedByGroup(_rows);
      });
    });
  }

  void _reorderOnHome(int oldIndex, int newIndex) {
    final List<_EditorRow> enabled = _rows
        .where((_EditorRow r) => r.group)
        .toList();
    final _EditorRow moved = enabled.removeAt(oldIndex);
    enabled.insert(newIndex, moved);
    setState(() {
      _rows = <_EditorRow>[
        ...enabled,
        ..._rows.where((_EditorRow r) => !r.group),
      ];
    });
  }

  void _resetDefaults() {
    AppHaptics.tick();
    setState(() {
      _rows = _buildRows(HomeWidgetsNotifier.defaults());
    });
  }

  Future<void> _save() async {
    await ref
        .read(homeWidgetsProvider.notifier)
        .saveAll(<HomeWidgetPreference>[
          for (final _EditorRow r in _rows) r.pref,
        ]);
    AppHaptics.confirm();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final List<_EditorRow> onHome = _rows
        .where((_EditorRow r) => r.group)
        .toList(growable: false);
    final List<_EditorRow> more = _rows
        .where((_EditorRow r) => !r.group)
        .toList(growable: false);
    final double bottom = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: c.surface,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: Stack(
              children: <Widget>[
                HeaderPage(
                  header: AppHeader(
                    title: 'Customize Home',
                    leading: AppIconButton(
                      icon: Icons.close_rounded,
                      semanticLabel: 'Close without saving',
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    actions: <Widget>[
                      AppButton(
                        label: 'Reset',
                        compact: true,
                        type: AppButtonType.text,
                        onPressed: _resetDefaults,
                      ),
                    ],
                  ),
                  body: CustomScrollView(
                    slivers: <Widget>[
                      HeaderPage.sliverGap(),
                      const SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          Space.screen,
                          Space.md,
                          Space.screen,
                          Space.sm,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: SectionHeader(
                            label: 'On your Home',
                            note: 'Drag handles to reorder',
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.screen,
                        ),
                        sliver: SliverReorderableList(
                          itemCount: onHome.length,
                          onReorderItem: _reorderOnHome,
                          proxyDecorator: (
                            Widget child,
                            int index,
                            Animation<double> animation,
                          ) =>
                              Material(
                                color: c.surfaceContainerHigh,
                                elevation: 4,
                                shadowColor: c.shadow,
                                borderRadius: Radii.cardR,
                                child: child,
                              ),
                          itemBuilder: (BuildContext context, int i) {
                            final _EditorRow row = onHome[i];
                            return _WidgetRowTile(
                              key: ValueKey<HomeWidgetId>(row.pref.id),
                              row: row,
                              dragIndex: i,
                              animateIn: _justMoved.remove(row.pref.id),
                              onToggle: (bool v) => _toggle(row, v),
                            );
                          },
                        ),
                      ),
                      if (more.isNotEmpty) ...<Widget>[
                        const SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            Space.screen,
                            Space.section,
                            Space.screen,
                            Space.sm,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: SectionHeader(label: 'More widgets'),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Space.screen,
                          ),
                          sliver: SliverList.builder(
                            itemCount: more.length,
                            itemBuilder: (BuildContext context, int i) {
                              final _EditorRow row = more[i];
                              return _WidgetRowTile(
                                key: ValueKey<HomeWidgetId>(row.pref.id),
                                row: row,
                                dragIndex: null,
                                animateIn: _justMoved.remove(row.pref.id),
                                onToggle: (bool v) => _toggle(row, v),
                              );
                            },
                          ),
                        ),
                      ],
                      const SliverToBoxAdapter(
                        child: SizedBox(height: Space.xl),
                      ),
                    ],
                  ),
                ),
                // Part L12: 24dp fade mask ignoring pointers directly above sticky CTA.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 24,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: <Color>[
                            c.surface.withValues(alpha: 0),
                            c.surface,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          ColoredBox(
            color: c.surface,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                Space.screen,
                Space.sm,
                Space.screen,
                bottom + Space.lg,
              ),
              child: AppButton(
                label: 'Save changes',
                fullWidth: true,
                onPressed: _dirty ? _save : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WidgetRowTile extends StatelessWidget {
  const _WidgetRowTile({
    required this.row,
    required this.dragIndex,
    required this.animateIn,
    required this.onToggle,
    super.key,
  });

  final _EditorRow row;
  final int? dragIndex;
  final bool animateIn;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final HomeWidgetId meta = row.pref.id;

    return MotionListItem(
      animateIn: animateIn,
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: Material(
          color: c.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: Radii.cardR,
            side: BorderSide(color: c.outline),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            enableFeedback: false,
            splashFactory: NoSplash.splashFactory,
            onTap: () => onToggle(!row.pref.enabled),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.md,
                vertical: Space.md,
              ),
              child: Row(
                spacing: Space.md,
                children: <Widget>[
                  if (dragIndex != null)
                    ReorderableDragStartListener(
                      index: dragIndex!,
                      child: SizedBox(
                        width: IconSpec.tapTarget,
                        height: IconSpec.tapTarget,
                        child: Center(
                          child: Icon(
                            Icons.drag_handle_rounded,
                            size: IconSpec.size,
                            color: c.iconMuted,
                          ),
                        ),
                      ),
                    ),
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: row.pref.enabled
                          ? c.primaryContainer
                          : c.surfaceContainerHigh,
                      borderRadius: Radii.squircleR,
                    ),
                    child: Icon(
                      meta.icon,
                      size: 20,
                      color: row.pref.enabled
                          ? c.onPrimaryContainer
                          : c.iconMuted,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: <Widget>[
                        Text(
                          meta.title,
                          style: AppType.titleMedium.copyWith(
                            color: c.onSurface,
                          ),
                        ),
                        Text(
                          meta.dataGated
                              ? '${meta.subtitle} (when active)'
                              : meta.subtitle,
                          style: AppType.bodySmall.copyWith(
                            color: c.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: row.pref.enabled,
                    onChanged: onToggle,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
