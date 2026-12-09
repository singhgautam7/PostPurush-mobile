import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../motion/motion.dart';
import '../theme/app_theme.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// One entry in a contextual overflow menu, or a hairline divider.
class AppMenuEntry<T> {
  const AppMenuEntry({
    required this.value,
    required this.label,
    this.icon,
    this.note,
    this.subtitle,
    this.danger = false,
    this.selected = false,
    this.enabled = true,
    this.leading,
  }) : divider = false;

  const AppMenuEntry.divider()
    : value = null,
      label = '',
      icon = null,
      note = null,
      subtitle = null,
      danger = false,
      selected = false,
      enabled = true,
      leading = null,
      divider = true;

  final T? value;
  final String label;
  final IconData? icon;
  final String? note;
  final String? subtitle;
  final bool danger;
  final bool selected;
  final bool enabled;
  final Widget? leading;
  final bool divider;
}

/// Anchored single-panel menu (`_AppMenuRoute` — fades and drops as one layer).
Future<T?> showAppMenu<T>({
  required BuildContext context,
  required List<AppMenuEntry<T>> entries,
  BuildContext? anchorContext,
  Offset? globalPosition,
  String? header,
  double width = 260,
}) {
  final NavigatorState nav = Navigator.of(context, rootNavigator: true);
  final RenderBox overlay = nav.overlay!.context.findRenderObject()! as RenderBox;
  final RenderObject? box = (anchorContext ?? context).findRenderObject();
  final Rect anchor = globalPosition != null
      ? globalPosition & Size.zero
      : box is RenderBox
      ? Rect.fromPoints(
          box.localToGlobal(Offset.zero, ancestor: overlay),
          box.localToGlobal(
            box.size.bottomRight(Offset.zero),
            ancestor: overlay,
          ),
        )
      : Offset.zero & Size.zero;

  return nav.push(
    _AppMenuRoute<T>(
      entries: entries,
      anchor: anchor,
      minWidth: math.max(200, width),
      header: header,
      level: Motion.levelOf(context),
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      themes: InheritedTheme.capture(from: context, to: nav.context),
    ),
  );
}

class _AppMenuRoute<T> extends PopupRoute<T> {
  _AppMenuRoute({
    required this.entries,
    required this.anchor,
    required this.minWidth,
    required this.header,
    required this.level,
    required this.barrierLabel,
    required this.themes,
  });

  final List<AppMenuEntry<T>> entries;
  final Rect anchor;
  final double minWidth;
  final String? header;
  final MotionLevel level;
  final CapturedThemes themes;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration =>
      level == MotionLevel.off ? Motion.fxInstant : Motion.fxFast;

  @override
  Duration get reverseTransitionDuration => Motion.fxInstant;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondary,
  ) {
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    final AppColors c = context.colors;
    return CustomSingleChildLayout(
      delegate: _MenuLayout(anchor, safe),
      child: themes.wrap(
        Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: MaterialLocalizations.of(context).popupMenuLabel,
          child: RepaintBoundary(
            child: AppMenuPanel(
              minWidth: minWidth,
              children: <Widget>[
                if (header != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Space.md,
                      Space.sm,
                      Space.md,
                      Space.xs,
                    ),
                    child: Text(
                      header!.toUpperCase(),
                      style: AppType.sectionHeader.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ),
                for (final AppMenuEntry<T> e in entries)
                  if (e.divider)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.md,
                        vertical: Space.xs,
                      ),
                      child: Divider(color: c.divider, height: 1),
                    )
                  else
                    AppMenuRow(
                      icon: e.icon,
                      leading: e.leading,
                      label: e.label,
                      subtitle: e.subtitle ?? e.note,
                      selected: e.selected,
                      danger: e.danger,
                      enabled: e.enabled,
                      onTap: e.enabled
                          ? () {
                              AppHaptics.tick();
                              Navigator.of(context).pop(e.value);
                            }
                          : null,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondary,
    Widget child,
  ) {
    final Widget faded = FadeTransition(
      opacity: CurvedAnimation(
        parent: animation,
        curve: Motion.curveEffects,
        reverseCurve: Curves.linear,
      ),
      child: child,
    );
    if (level != MotionLevel.expressive) return faded;
    return AnimatedBuilder(
      animation: animation,
      child: faded,
      builder: (BuildContext _, Widget? ch) => Transform.translate(
        offset: Offset(
          0,
          -Space.sm * (1 - Motion.decelerate.transform(animation.value)),
        ),
        child: ch,
      ),
    );
  }
}

class _MenuLayout extends SingleChildLayoutDelegate {
  const _MenuLayout(this.anchor, this.safe);

  final Rect anchor;
  final EdgeInsets safe;
  static const double _edge = Space.sm;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(
        constraints.biggest,
      ).deflate(safe + const EdgeInsets.all(_edge));

  @override
  Offset getPositionForChild(Size size, Size child) {
    final double maxY = math.max(
      safe.top + _edge,
      size.height - safe.bottom - _edge - child.height,
    );
    final double maxX = math.max(_edge, size.width - _edge - child.width);
    final double below = anchor.bottom + Space.xs;
    final double above = anchor.top - Space.xs - child.height;
    final double y = below > maxY && above >= safe.top + _edge ? above : below;
    final double x = anchor.center.dx > size.width / 2 && !anchor.isEmpty
        ? anchor.right - child.width
        : anchor.left;
    return Offset(x.clamp(_edge, maxX), y.clamp(safe.top + _edge, maxY));
  }

  @override
  bool shouldRelayout(_MenuLayout oldWidget) =>
      anchor != oldWidget.anchor || safe != oldWidget.safe;
}

class AppMenuPanel extends StatelessWidget {
  const AppMenuPanel({
    required this.children,
    this.minWidth = 200,
    super.key,
  });

  final List<Widget> children;
  final double minWidth;
  static const double maxWidth = 320;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Material(
      color: c.surfaceContainer,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: Radii.cardR,
        side: BorderSide(color: c.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: minWidth, maxWidth: maxWidth),
        child: IntrinsicWidth(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

class AppMenuRow extends StatelessWidget {
  const AppMenuRow({
    required this.label,
    this.icon,
    this.leading,
    this.subtitle,
    this.selected = false,
    this.danger = false,
    this.enabled = true,
    this.onTap,
    super.key,
  });

  final IconData? icon;
  final Widget? leading;
  final String label;
  final String? subtitle;
  final bool selected;
  final bool danger;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final Color fg = !enabled
        ? c.onSurfaceMuted
        : danger
        ? c.danger
        : (selected ? c.onPrimaryContainer : c.onSurface);
    final Color iconColor = !enabled
        ? c.onSurfaceMuted
        : danger
        ? c.danger
        : (selected ? c.onPrimaryContainer : c.onSurfaceVariant);

    final Widget row = Container(
      constraints: const BoxConstraints(minHeight: IconSpec.tapTarget),
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
      decoration: selected
          ? BoxDecoration(
              color: c.primaryContainer,
              borderRadius: Radii.squircleR,
            )
          : null,
      child: Row(
        children: <Widget>[
          if (leading != null) ...<Widget>[
            leading!,
            const SizedBox(width: Space.md),
          ] else if (icon != null) ...<Widget>[
            Icon(icon, size: 20, color: iconColor),
            const SizedBox(width: Space.md),
          ],
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.sm),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    label,
                    style: AppType.titleSmall.weight(500).copyWith(color: fg),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: AppType.bodySmall.copyWith(
                        color: enabled ? c.onSurfaceVariant : c.onSurfaceMuted,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (selected) ...<Widget>[
            const SizedBox(width: Space.md),
            Icon(Icons.check_rounded, size: 20, color: c.onPrimaryContainer),
          ],
        ],
      ),
    );
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      label: subtitle == null ? label : '$label, $subtitle',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        enableFeedback: false,
        onTap: onTap,
        borderRadius: Radii.squircleR,
        child: row,
      ),
    );
  }
}
