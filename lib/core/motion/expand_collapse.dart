import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'motion_level.dart';
import 'spring_curve.dart';

/// Animated vertical reveal of [child] using `Align.heightFactor` + `Offstage`
/// once settled collapsed.
class ExpandCollapse extends StatefulWidget {
  const ExpandCollapse({
    required this.expanded,
    required this.child,
    this.alignment = Alignment.topCenter,
    super.key,
  });

  final bool expanded;
  final Widget child;
  final Alignment alignment;

  @override
  State<ExpandCollapse> createState() => _ExpandCollapseState();
}

class _ExpandCollapseState extends State<ExpandCollapse>
    with TickerProviderStateMixin {
  late final AnimationController _height = AnimationController.unbounded(
    vsync: this,
    value: widget.expanded ? 1 : 0,
  );
  late final AnimationController _fade = AnimationController(
    vsync: this,
    value: widget.expanded ? 1 : 0,
  );
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    _hidden = !widget.expanded;
    _height.addListener(_onHeightChanged);
  }

  void _onHeightChanged() {
    final bool hidden = !widget.expanded && _height.value <= 0.001;
    if (hidden != _hidden) setState(() => _hidden = hidden);
  }

  @override
  void didUpdateWidget(ExpandCollapse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expanded == widget.expanded) return;
    final MotionLevel level = Motion.levelOf(context);
    final bool open = widget.expanded;
    setState(() => _hidden = false);
    if (level == MotionLevel.off) {
      _height.value = open ? 1 : 0;
      _fade.animateTo(
        open ? 1 : 0,
        duration: Motion.fxInstant,
        curve: Motion.curveEffects,
      );
      return;
    }
    _height.springTo(
      open ? 1 : 0,
      Motion.spatial(
        level,
        open ? Motion.springDefault : Motion.springStandard,
      ),
    );
    if (open) {
      const Duration delay = Duration(milliseconds: 40);
      final Duration total = delay + Motion.fxFast;
      _fade.animateTo(
        1,
        duration: total,
        curve: Interval(
          delay.inMicroseconds / total.inMicroseconds,
          1,
          curve: Motion.curveEffects,
        ),
      );
    } else {
      _fade.animateTo(
        0,
        duration: Motion.fxInstant,
        curve: Motion.curveEffects,
      );
    }
  }

  @override
  void dispose() {
    _height.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool hidden = !widget.expanded && _height.value <= 0.001;
    return ClipRect(
      child: AnimatedBuilder(
        animation: _height,
        child: Offstage(
          offstage: hidden,
          child: FadeTransition(opacity: _fade, child: widget.child),
        ),
        builder: (BuildContext context, Widget? child) => Align(
          heightFactor: math.max(0.0, _height.value),
          alignment: widget.alignment,
          child: child,
        ),
      ),
    );
  }
}

/// Spring-driven chevron rotation between 0 and [openDegrees] (90 for tree rows,
/// 180 for accordions).
class ChevronTurn extends StatefulWidget {
  const ChevronTurn({
    required this.expanded,
    this.openDegrees = 90,
    this.child,
    this.size = 24,
    this.color,
    super.key,
  });

  final bool expanded;
  final double openDegrees;
  final Widget? child;
  final double size;
  final Color? color;

  @override
  State<ChevronTurn> createState() => _ChevronTurnState();
}

class _ChevronTurnState extends State<ChevronTurn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: widget.expanded ? 1 : 0,
  );

  @override
  void didUpdateWidget(ChevronTurn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expanded == widget.expanded) return;
    final MotionLevel level = Motion.levelOf(context);
    final bool open = widget.expanded;
    if (level == MotionLevel.off) {
      _controller.value = open ? 1 : 0;
    } else {
      _controller.springTo(
        open ? 1 : 0,
        Motion.spatial(
          level,
          open ? Motion.springFast : Motion.springStandard,
        ),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Widget icon =
        widget.child ??
        Icon(
          widget.openDegrees > 90
              ? Icons.expand_more_rounded
              : Icons.chevron_right_rounded,
          size: widget.size,
          color: widget.color,
        );
    return AnimatedBuilder(
      animation: _controller,
      child: icon,
      builder: (BuildContext context, Widget? child) => Transform.rotate(
        angle: _controller.value * widget.openDegrees * math.pi / 180,
        child: child,
      ),
    );
  }
}
