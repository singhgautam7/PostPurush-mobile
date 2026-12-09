import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../core/motion/motion.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/palette.dart';
import '../core/theme/tokens.dart';
import '../core/theme/typography.dart';

class NavDestination {
  const NavDestination(this.icon, this.label);

  final IconData icon;
  final String label;
}

/// The four bottom-nav destinations: Home, Explore, Folders, More.
const List<NavDestination> kDestinations = <NavDestination>[
  NavDestination(Icons.home_outlined, 'Home'),
  NavDestination(Icons.explore_outlined, 'Explore'),
  NavDestination(Icons.folder_outlined, 'Folders'),
  NavDestination(Icons.tune_rounded, 'More'),
];

/// Floating nav pill with one painted stretching [NavIndicator],
/// [AnimatedWeight] on the active label, and tick haptics.
class NavPill extends StatelessWidget {
  const NavPill({required this.index, required this.onSelect, super.key});

  final int index;
  final ValueChanged<int> onSelect;

  static const double _item = NavSpec.item;
  static const double _gap = NavSpec.gap;
  static const double _labelExtra = 14 + 20 + 8 + 14 - _item;

  static double _labelWidth(BuildContext context, String label) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: label,
        style: Motion.weightStyle(AppType.titleSmall, 700),
      ),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final double w = tp.width;
    tp.dispose();
    return w;
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final bool labelOk = MediaQuery.textScalerOf(context).scale(13.5) <= 20;
    final double left = index * (_item + _gap);
    final double right =
        left +
        _item +
        (labelOk ? _labelExtra + _labelWidth(context, kDestinations[index].label) : 0);

    return RepaintBoundary(
      child: Container(
        height: NavSpec.height,
        padding: const EdgeInsets.all(NavSpec.padding - 1),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: Radii.fullR,
          border: Border.all(color: c.outline),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: c.shadow,
              blurRadius: Elevations.navPillBlur,
              offset: const Offset(0, Elevations.navPill),
            ),
          ],
        ),
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: NavIndicator(
                left: left,
                right: right,
                color: c.primaryContainer,
                destination: index,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: _gap,
              children: <Widget>[
                for (int i = 0; i < kDestinations.length; i++)
                  _NavItem(
                    destination: kDestinations[i],
                    selected: i == index,
                    showLabel: labelOk,
                    onTap: () {
                      if (i != index) AppHaptics.tick();
                      onSelect(i);
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Stretching pill indicator: leading edge tracks `springFast`, trailing edge
/// tracks `springDefault`; `springSubtle` at Subtle; `90 ms` cross-fade at Off.
class NavIndicator extends StatefulWidget {
  const NavIndicator({
    required this.left,
    required this.right,
    required this.color,
    required this.destination,
    super.key,
  });

  final double left;
  final double right;
  final Color color;
  final int destination;

  @override
  State<NavIndicator> createState() => _NavIndicatorState();
}

class _NavIndicatorState extends State<NavIndicator>
    with TickerProviderStateMixin {
  late final AnimationController _l = AnimationController.unbounded(
    vsync: this,
    value: widget.left,
  );
  late final AnimationController _r = AnimationController.unbounded(
    vsync: this,
    value: widget.right,
  );

  @override
  void didUpdateWidget(NavIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.left == widget.left && oldWidget.right == widget.right) return;
    final MotionLevel level = Motion.levelOf(context);
    if (level == MotionLevel.off) {
      _l.value = widget.left;
      _r.value = widget.right;
      return;
    }
    final bool movingRight = widget.left > oldWidget.left;
    final SpringDescription fast = Motion.spatial(level, Motion.springFast);
    final SpringDescription slow = Motion.spatial(level, Motion.springDefault);
    unawaited(
      _l
          .springTo(widget.left, movingRight ? slow : fast)
          .orCancel
          .catchError((_) {}),
    );
    unawaited(
      _r
          .springTo(widget.right, movingRight ? fast : slow)
          .orCancel
          .catchError((_) {}),
    );
  }

  @override
  void dispose() {
    _l.dispose();
    _r.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Motion.levelOf(context) == MotionLevel.off) {
      return AnimatedSwitcher(
        duration: Motion.fxInstant,
        child: SizedBox.expand(
          key: ValueKey<int>(widget.destination),
          child: CustomPaint(
            painter: _IndicatorPainter(
              AlwaysStoppedAnimation<double>(widget.left),
              AlwaysStoppedAnimation<double>(widget.right),
              widget.color,
            ),
          ),
        ),
      );
    }
    return RepaintBoundary(
      child: CustomPaint(
        painter: _IndicatorPainter(_l, _r, widget.color),
      ),
    );
  }
}

class _IndicatorPainter extends CustomPainter {
  _IndicatorPainter(this.l, this.r, this.color)
    : super(repaint: Listenable.merge(<Listenable>[l, r]));

  final ValueListenable<double> l;
  final ValueListenable<double> r;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double left = l.value;
    final double right = r.value;
    if (right <= left) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(left, 0, right, size.height),
        Radius.circular(size.height / 2),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_IndicatorPainter oldWidget) =>
      oldWidget.color != color || oldWidget.l != l || oldWidget.r != r;
}

class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.destination,
    required this.selected,
    required this.showLabel,
    required this.onTap,
  });

  final NavDestination destination;
  final bool selected;
  final bool showLabel;
  final VoidCallback onTap;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final MotionLevel level = Motion.levelOf(context);
    final bool selected = widget.selected;
    final Color fg = selected ? c.onPrimaryContainer : c.iconMuted;
    final bool wantLabel = widget.showLabel && selected;
    final SpringCurve curve = Motion.spatialCurve(level, Motion.defaultCurve);

    return Semantics(
      button: true,
      selected: selected,
      label: widget.destination.label,
      child: InkWell(
        enableFeedback: false,
        onTap: widget.onTap,
        onHighlightChanged: (bool v) => setState(() => _pressed = v),
        customBorder: const StadiumBorder(),
        child: SizedBox(
          height: NavSpec.item,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: wantLabel ? 1.0 : 0.0),
            duration: level == MotionLevel.off
                ? Duration.zero
                : curve.clamped.settle,
            curve: curve.clamped,
            builder: (BuildContext context, double t, Widget? _) =>
                TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: fg),
                  duration: level == MotionLevel.off
                      ? Duration.zero
                      : Motion.fxFast,
                  curve: Motion.curveEffects,
                  builder: (BuildContext context, Color? color, Widget? _) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SizedBox(width: 12 + 2 * t),
                      AnimatedScale(
                        scale: _pressed && level != MotionLevel.off ? 0.9 : 1,
                        duration: Motion.fastCurve.settle,
                        curve: Motion.fastCurve,
                        child: Icon(
                          widget.destination.icon,
                          size: IconSpec.small,
                          color: color,
                        ),
                      ),
                      if (t > 0.001)
                        ClipRect(
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            widthFactor: t,
                            child: Opacity(
                              opacity: t,
                              child: Padding(
                                padding: const EdgeInsets.only(left: Space.sm),
                                child: ExcludeSemantics(
                                  child: AnimatedWeight(
                                    widget.destination.label,
                                    isActive: selected,
                                    style: AppType.titleSmall.copyWith(
                                      color: color,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(width: 12),
                    ],
                  ),
                ),
          ),
        ),
      ),
    );
  }
}

/// Primary floating action button paired beside the bottom nav pill.
///
/// Circle (`30 dp` radius) morphs to a `12 dp` squircle on press with tactile
/// scale (`0.96`).
class NavFab extends StatelessWidget {
  const NavFab({required this.onTap, required this.onLongPress, super.key});

  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Semantics(
      button: true,
      label: 'New request. Long press for quick actions',
      child: Pressable(
        kind: PressKind.fab,
        restRadius: NavSpec.height / 2,
        pressedRadius: Radii.squircle,
        haptic: false,
        builder: (BuildContext context, double radius, double pressed) =>
            Material(
              color: Color.lerp(
                c.primary,
                c.primaryPressed,
                pressed.clamp(0.0, 1.0),
              ),
              animationDuration: Duration.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius),
              ),
              elevation: Elevations.navPill,
              shadowColor: c.shadow,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                enableFeedback: false,
                onTap: () {
                  AppHaptics.tick();
                  onTap();
                },
                onLongPress: () {
                  AppHaptics.longPress();
                  onLongPress();
                },
                child: SizedBox(
                  width: NavSpec.height,
                  height: NavSpec.height,
                  child: Icon(
                    Icons.add_rounded,
                    size: 26,
                    color: c.onPrimary,
                  ),
                ),
              ),
            ),
      ),
    );
  }
}
