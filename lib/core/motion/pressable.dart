import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'haptics.dart';
import 'motion_level.dart';
import 'spring_curve.dart';

/// Category of surface being pressed; determines scale and corner morph targets.
enum PressKind { card, row, button, iconButton, fab, chip }

/// Tactile press response: scale + optional corner radius morph driven on an
/// unbounded spring controller that retargets mid-flight and stops at rest.
///
/// Listener-based so nested tap handlers (`InkWell`, `GestureDetector`) keep
/// receiving gestures cleanly. Supply [onTap]/[onLongPress] only when there is
/// no inner tap handler.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    this.child,
    this.builder,
    this.onTap,
    this.onLongPress,
    this.kind = PressKind.card,
    this.restRadius,
    this.pressedRadius,
    this.morphCorners,
    this.enabled = true,
    this.haptic = true,
  }) : assert((child == null) != (builder == null));

  final Widget? child;
  final Widget Function(BuildContext context, double radius, double pressed)?
  builder;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final PressKind kind;
  final double? restRadius;
  final double? pressedRadius;
  final bool? morphCorners;
  final bool enabled;

  /// Plays a light tap tick on release inside touch slop. Disable when the
  /// inner tap handler (`AppButton`, `PillChip`, etc.) already fires its own
  /// haptic so a tap never ticks twice.
  final bool haptic;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _value = ValueNotifier<double>(0);
  AnimationController? _controller;
  Offset? _down;
  Offset? _tapAt;

  AnimationController get _ctrl =>
      _controller ??= AnimationController.unbounded(vsync: this)
        ..addListener(() => _value.value = _controller!.value);

  @override
  void dispose() {
    _controller?.dispose();
    _value.dispose();
    super.dispose();
  }

  bool get _morphs =>
      widget.morphCorners ??
      switch (widget.kind) {
        PressKind.card || PressKind.row => false,
        _ => true,
      };

  double _scale(MotionLevel level) {
    if (level == MotionLevel.off) return 1.0;
    if (level == MotionLevel.subtle) {
      return switch (widget.kind) {
        PressKind.card ||
        PressKind.row ||
        PressKind.button => Motion.pressScaleSubtle,
        _ => 1.0,
      };
    }
    return switch (widget.kind) {
      PressKind.card || PressKind.row => Motion.pressScaleCard,
      PressKind.fab => Motion.pressScaleFab,
      PressKind.chip => Motion.pressScaleChip,
      _ => 1.0,
    };
  }

  double get _rest =>
      widget.restRadius ??
      switch (widget.kind) {
        PressKind.button || PressKind.iconButton => 20,
        PressKind.fab => 16,
        PressKind.chip => 8,
        _ => Radii.card,
      };

  double get _pressed =>
      widget.pressedRadius ??
      switch (widget.kind) {
        PressKind.button => 8,
        PressKind.iconButton || PressKind.fab => 12,
        PressKind.chip => 6,
        _ => _rest,
      };

  void _press(PointerDownEvent e) {
    if (!widget.enabled) return;
    _tapAt = e.position;
    final MotionLevel level = Motion.levelOf(context);
    if (level == MotionLevel.off) return;
    _down = e.position;
    _ctrl.springTo(1, Motion.spatial(level, Motion.springFast));
  }

  void _release([PointerEvent? _]) {
    if (_down == null) return;
    _down = null;
    final MotionLevel level = Motion.levelOf(context);
    if (level == MotionLevel.off) {
      _ctrl.value = 0;
      return;
    }
    final SpringDescription up = _morphs
        ? Motion.springFast
        : Motion.springDefault;
    _ctrl.springTo(0, Motion.spatial(level, up));
  }

  void _up(PointerUpEvent e) {
    if (_tapAt != null && widget.haptic && widget.enabled) {
      AppHaptics.tick();
    }
    _tapAt = null;
    _release(e);
  }

  void _cancel(PointerCancelEvent e) {
    _tapAt = null;
    _release(e);
  }

  void _move(PointerMoveEvent e) {
    final Offset? tapAt = _tapAt;
    if (tapAt != null && (e.position - tapAt).distance > kTouchSlop) {
      _tapAt = null;
    }
    final Offset? down = _down;
    if (down != null && (e.position - down).distance > kTouchSlop) {
      _release();
    }
  }

  @override
  Widget build(BuildContext context) {
    final MotionLevel level = Motion.levelOf(context);
    final double scale = _scale(level);
    final bool morph = _morphs && level == MotionLevel.expressive;
    final double rest = _rest;
    final double pressed = _pressed;

    Widget body = AnimatedBuilder(
      animation: _value,
      child: widget.child,
      builder: (BuildContext context, Widget? child) {
        final double v = _value.value;
        final Widget inner =
            widget.builder?.call(
              context,
              morph ? math.max(0.0, rest + (pressed - rest) * v) : rest,
              v,
            ) ??
            child!;
        if (scale == 1.0) return inner;
        return Transform.scale(scale: 1 + (scale - 1) * v, child: inner);
      },
    );
    if (widget.onTap != null || widget.onLongPress != null) {
      body = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        onLongPress: widget.enabled && widget.onLongPress != null
            ? () {
                AppHaptics.longPress();
                widget.onLongPress!();
              }
            : null,
        child: body,
      );
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _press,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _cancel,
      child: body,
    );
  }
}
