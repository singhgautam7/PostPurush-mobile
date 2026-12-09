import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'motion_level.dart';
import 'spring_curve.dart';

/// List row insert/remove animation using spring height + fade/scale.
class MotionListItem extends StatefulWidget {
  const MotionListItem({
    required this.child,
    this.present = true,
    this.animateIn = false,
    this.onRemoved,
    super.key,
  });

  final Widget child;
  final bool present;
  final bool animateIn;
  final VoidCallback? onRemoved;

  @override
  State<MotionListItem> createState() => _MotionListItemState();
}

class _MotionListItemState extends State<MotionListItem>
    with TickerProviderStateMixin {
  double _size = 1;
  double _scale = 1;
  double _fade = 1;
  AnimationController? _sizeC;
  AnimationController? _scaleC;
  AnimationController? _fadeC;
  bool _started = false;
  bool _removing = false;

  AnimationController _make(
    double from,
    void Function(double) set, {
    bool unbounded = true,
  }) {
    final AnimationController c = unbounded
        ? AnimationController.unbounded(vsync: this, value: from)
        : AnimationController(vsync: this, value: from);
    c.addListener(() => setState(() => set(c.value)));
    return c;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.animateIn) _insert(Motion.levelOf(context));
    if (!widget.present) _remove(Motion.levelOf(context));
  }

  @override
  void didUpdateWidget(MotionListItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.present && !widget.present) {
      _remove(Motion.levelOf(context));
    }
  }

  void _insert(MotionLevel level) {
    _fade = 0;
    _fadeC = _make(0, (double v) => _fade = v, unbounded: false);
    if (level == MotionLevel.off) {
      _fadeC!.animateTo(
        1,
        duration: Motion.fxInstant,
        curve: Motion.curveEffects,
      );
      return;
    }
    _fadeC!.animateTo(1, duration: Motion.fxFast, curve: Motion.curveEffects);
    _size = 0;
    _sizeC = _make(0, (double v) => _size = v.clamp(0.0, 1.0));
    _sizeC!.springTo(1, Motion.spatial(level, Motion.springStandard));
    if (level == MotionLevel.expressive) {
      _scale = 0.92;
      _scaleC = _make(0.92, (double v) => _scale = v);
      _scaleC!.springTo(1, Motion.springDefault);
    }
  }

  Future<void> _remove(MotionLevel level) async {
    if (_removing) return;
    _removing = true;
    _fadeC ??= _make(_fade, (double v) => _fade = v, unbounded: false);
    if (level == MotionLevel.off) {
      await _fadeC!
          .animateTo(
            0,
            duration: Motion.fxInstant,
            curve: Motion.curveEffects,
          )
          .orCancel
          .catchError((_) {});
      if (mounted) widget.onRemoved?.call();
      return;
    }
    final TickerFuture fade = _fadeC!.animateTo(
      0,
      duration: level == MotionLevel.subtle ? Motion.fxFast : Motion.fxInstant,
      curve: Motion.curveEffects,
    );
    if (level == MotionLevel.expressive) {
      _scaleC ??= _make(_scale, (double v) => _scale = v);
      unawaited(_scaleC!.springTo(0.96, Motion.springFast).orCancel.catchError((_) {}));
      await fade.orCancel.catchError((_) {});
    }
    if (!mounted) return;
    _sizeC ??= _make(_size, (double v) => _size = v.clamp(0.0, 1.0));
    await _sizeC!
        .springTo(0, Motion.spatial(level, Motion.springStandard))
        .orCancel
        .catchError((_) {});
    if (mounted) widget.onRemoved?.call();
  }

  @override
  void dispose() {
    _sizeC?.dispose();
    _scaleC?.dispose();
    _fadeC?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool settled = _size == 1 && _scale == 1 && _fade == 1;
    return ClipRect(
      clipBehavior: settled ? Clip.none : Clip.hardEdge,
      child: Align(
        heightFactor: _size,
        alignment: Alignment.topCenter,
        child: Opacity(
          opacity: _fade.clamp(0.0, 1.0),
          child: Transform.scale(scale: _scale, child: widget.child),
        ),
      ),
    );
  }
}

/// First-load entrance: fade + subtle vertical rise staggered by index.
class StaggeredEntrance extends StatefulWidget {
  const StaggeredEntrance({
    required this.index,
    required this.child,
    this.animate = true,
    super.key,
  });

  final int index;
  final Widget child;
  final bool animate;

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  double _rise = 0;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final MotionLevel level = Motion.levelOf(context);
    if (!widget.animate || level == MotionLevel.off) return;
    _rise = level == MotionLevel.subtle ? 4 : 8;
    final Duration delay = Motion.staggerDelay(widget.index);
    final Duration total = delay + Motion.fxFast;
    _controller = AnimationController(vsync: this, duration: total)
      ..animateTo(
        1,
        curve: Interval(
          delay.inMicroseconds / total.inMicroseconds,
          1,
          curve: Motion.curveEffects,
        ),
      );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AnimationController? c = _controller;
    if (c == null) return widget.child;
    return AnimatedBuilder(
      animation: c,
      child: widget.child,
      builder: (BuildContext context, Widget? child) {
        final double t = c.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * _rise),
            child: child,
          ),
        );
      },
    );
  }
}
