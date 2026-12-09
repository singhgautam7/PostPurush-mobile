import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'motion_level.dart';

/// Variable-font `'wght'` transition reserving the active weight's width via
/// [TextPainter] so neighboring items do not jitter while weight animates.
class AnimatedWeight extends StatelessWidget {
  const AnimatedWeight(
    this.text, {
    required this.isActive,
    this.style,
    this.restColor,
    this.rest = 500,
    this.active = 700,
    this.textAlign,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    super.key,
  });

  final String text;
  final bool isActive;
  final TextStyle? style;
  final Color? restColor;
  final double rest;
  final double active;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final TextStyle base = style ?? DefaultTextStyle.of(context).style;
    final bool off = Motion.levelOf(context) == MotionLevel.off;
    final double heavy = active > rest ? active : rest;
    final TextPainter tp = TextPainter(
      text: TextSpan(text: text, style: Motion.weightStyle(base, heavy)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: maxLines,
    )..layout();
    final double reserve = tp.width;
    tp.dispose();

    final Color? activeColor = base.color;
    final Color? targetColor = isActive ? activeColor : (restColor ?? activeColor);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: isActive ? active : rest),
      duration: off ? Duration.zero : Motion.fxDefault,
      curve: Motion.curveEffects,
      builder: (BuildContext context, double w, Widget? _) {
        final TextStyle sized = Motion.weightStyle(base, w);
        if (restColor == null || activeColor == null) {
          return ConstrainedBox(
            constraints: BoxConstraints(minWidth: reserve),
            child: Text(
              text,
              style: sized,
              textAlign: textAlign ?? TextAlign.start,
              maxLines: maxLines,
              overflow: overflow,
            ),
          );
        }
        return TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: targetColor),
          duration: off ? Duration.zero : Motion.fxFast,
          curve: Motion.curveEffects,
          builder: (BuildContext context, Color? col, Widget? _) =>
              ConstrainedBox(
            constraints: BoxConstraints(minWidth: reserve),
            child: Text(
              text,
              style: sized.copyWith(color: col),
              textAlign: textAlign ?? TextAlign.start,
              maxLines: maxLines,
              overflow: overflow,
            ),
          ),
        );
      },
    );
  }
}
