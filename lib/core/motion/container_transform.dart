import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'motion_level.dart';
import 'spring_curve.dart';

/// Global bounds of [key] at tap time before pushing a container transform route.
Rect? globalRectOf(GlobalKey key) {
  final RenderObject? ro = key.currentContext?.findRenderObject();
  if (ro is! RenderBox || !ro.attached || !ro.hasSize) return null;
  return ro.localToGlobal(Offset.zero) & ro.size;
}

/// Container-transform page builder for card/row -> detail pushes.
CustomTransitionPage<T> containerTransformPage<T>({
  required LocalKey key,
  required Widget child,
  Rect? sourceRect,
  Color? containerColor,
}) {
  return CustomTransitionPage<T>(
    key: key,
    child: child,
    transitionDuration: Motion.slowCurve.settle,
    reverseTransitionDuration: Motion.standardCurve.settle,
    transitionsBuilder: (
      BuildContext context,
      Animation<double> animation,
      Animation<double> secondaryAnimation,
      Widget child,
    ) => containerTransformTransition(
      context,
      animation,
      child,
      level: Motion.levelOf(context),
      sourceRect: sourceRect,
      color: containerColor,
    ),
  );
}

Widget containerTransformTransition(
  BuildContext context,
  Animation<double> animation,
  Widget child, {
  required MotionLevel level,
  Rect? sourceRect,
  Color? color,
}) {
  final Color container = color ?? context.colors.surfaceContainer;
  final SpringCurve fwd = level == MotionLevel.subtle
      ? Motion.subtleCurve
      : Motion.slowCurve;
  final Curve rev = level == MotionLevel.subtle
      ? Motion.subtleCurve.flipped
      : Motion.standardCurve.flipped;
  final Interval fade = Interval(
    0.3,
    math.min(1.0, 0.3 + Motion.fxFast.inMilliseconds / fwd.settle.inMilliseconds),
    curve: Motion.curveEffects,
  );

  if (level == MotionLevel.off) {
    return FadeTransition(opacity: animation, child: child);
  }
  final Rect? bounds = level == MotionLevel.expressive ? sourceRect : null;
  return AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (BuildContext context, Widget? child) {
      final bool reversing = animation.status == AnimationStatus.reverse;
      final double t = (reversing ? rev : fwd).transform(animation.value);
      if (bounds == null) {
        final double o = reversing
            ? animation.value
            : fade.transform(animation.value);
        return Opacity(
          opacity: o.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 4 * (1 - t.clamp(0.0, 1.0))),
            child: child,
          ),
        );
      }
      final Rect full = Offset.zero & MediaQuery.sizeOf(context);
      final Rect rect = Rect.lerp(bounds, full, t)!;
      final double r = math.max(0.0, 16 * (1 - t));
      return Stack(
        children: <Widget>[
          Positioned.fill(
            child: ClipRRect(
              clipper: _RectClipper(rect, r),
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  ColoredBox(color: container),
                  Opacity(
                    opacity: (reversing
                            ? animation.value
                            : fade.transform(animation.value))
                        .clamp(0.0, 1.0),
                    child: child,
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _RectClipper extends CustomClipper<RRect> {
  _RectClipper(this.rect, this.radius);

  final Rect rect;
  final double radius;

  @override
  RRect getClip(Size size) =>
      RRect.fromRectAndRadius(rect, Radius.circular(radius));

  @override
  bool shouldReclip(_RectClipper oldClipper) =>
      oldClipper.rect != rect || oldClipper.radius != radius;
}
