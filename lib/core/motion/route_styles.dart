import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'motion_level.dart';
import 'spring_curve.dart';

AnimationStyle appSheetStyle(BuildContext context) => _style(
  Motion.levelOf(context),
  Motion.slowCurve,
  reverse: Motion.standardCurve,
);

AnimationStyle appDialogStyle(BuildContext context) =>
    _style(Motion.levelOf(context), Motion.defaultCurve);

AnimationStyle _style(
  MotionLevel level,
  SpringCurve spring, {
  SpringCurve? reverse,
}) {
  if (level == MotionLevel.off) {
    return const AnimationStyle(
      curve: Curves.linear,
      duration: Motion.fxInstant,
      reverseCurve: Curves.linear,
      reverseDuration: Motion.fxInstant,
    );
  }
  final SpringCurve inCurve = Motion.spatialCurve(level, spring);
  final SpringCurve outCurve = level == MotionLevel.subtle
      ? Motion.subtleCurve
      : (reverse ?? spring);
  return AnimationStyle(
    curve: inCurve.clamped,
    duration: inCurve.settle,
    reverseCurve: outCurve.clamped,
    reverseDuration: outCurve.settle,
  );
}
