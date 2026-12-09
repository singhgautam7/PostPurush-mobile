import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../theme/tokens.dart';
import 'motion_level.dart';

/// Root-level circular theme reveal overlay matching Kuber's `ThemeRipple`.
///
/// Captures the current frame on a GPU `RepaintBoundary` (`toImageSync`),
/// applies the theme change underneath while holding a cover for two frames,
/// then expands an even-odd circular hole from `globalPosition` to the
/// farthest screen corner (`800 ms` Expressive, `500 ms` Subtle on
/// `easeInOutSine`; `90 ms` cross-fade at Off).
class ThemeRipple extends StatefulWidget {
  const ThemeRipple({required this.child, super.key});

  final Widget child;

  static ThemeRippleHandle? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_RippleScope>()?.handle;

  static ThemeRippleHandle of(BuildContext context) =>
      maybeOf(context) ?? const _NoRipple();

  @override
  State<ThemeRipple> createState() => ThemeRippleState();
}

abstract interface class ThemeRippleHandle {
  Future<void> run(Offset globalPosition, FutureOr<void> Function() apply);
}

class _NoRipple implements ThemeRippleHandle {
  const _NoRipple();

  @override
  Future<void> run(
    Offset globalPosition,
    FutureOr<void> Function() apply,
  ) async => apply();
}

class _RippleScope extends InheritedWidget {
  const _RippleScope({required this.handle, required super.child});

  final ThemeRippleHandle handle;

  @override
  bool updateShouldNotify(_RippleScope oldWidget) => false;
}

class _Ripple {
  _Ripple(this.image, this.center, this.controller);

  final ui.Image image;
  final Offset center;
  final AnimationController controller;
}

class ThemeRippleState extends State<ThemeRipple>
    with TickerProviderStateMixin
    implements ThemeRippleHandle {
  final GlobalKey _boundary = GlobalKey();
  final List<_Ripple> _ripples = <_Ripple>[];
  final Set<Timer> _timers = <Timer>{};
  MotionLevel _level = MotionLevel.expressive;

  @visibleForTesting
  int get active => _ripples.length;

  @override
  Future<void> run(
    Offset globalPosition,
    FutureOr<void> Function() apply,
  ) async {
    ui.Image? image;
    try {
      final RenderObject? ro = _boundary.currentContext?.findRenderObject();
      if (ro is RenderRepaintBoundary) {
        image = ro.toImageSync(pixelRatio: View.of(context).devicePixelRatio);
      }
    } catch (e) {
      debugPrint('PostPurush: theme snapshot failed, applying directly: $e');
    }
    if (image == null || !mounted) {
      image?.dispose();
      await apply();
      return;
    }

    for (final _Ripple r in _ripples) {
      r.controller.dispose();
      r.image.dispose();
    }
    _ripples.clear();

    final bool off = _level == MotionLevel.off;
    final AnimationController c = AnimationController(
      vsync: this,
      duration: off
          ? Motion.fxInstant
          : (_level == MotionLevel.subtle
                ? Motion.themeRevealSubtle
                : Motion.themeReveal),
    );
    final RenderBox box = context.findRenderObject()! as RenderBox;
    final _Ripple ripple = _Ripple(
      image,
      box.globalToLocal(globalPosition),
      c,
    );
    setState(() => _ripples.add(ripple));

    try {
      final FutureOr<void> res = apply();
      if (res is Future<void>) {
        final Completer<void> gate = Completer<void>();
        late final Timer timeout;
        timeout = Timer(const Duration(milliseconds: 800), () {
          _timers.remove(timeout);
          if (!gate.isCompleted) gate.complete();
        });
        _timers.add(timeout);
        unawaited(
          res.whenComplete(() {
            timeout.cancel();
            _timers.remove(timeout);
            if (!gate.isCompleted) gate.complete();
          }),
        );
        await gate.future;
      }
    } catch (e) {
      debugPrint('PostPurush: theme apply failed: $e');
    }

    await SchedulerBinding.instance.endOfFrame;
    await SchedulerBinding.instance.endOfFrame;
    if (!mounted || !_ripples.contains(ripple)) return;

    unawaited(
      c.forward().whenComplete(() {
        if (!mounted || !_ripples.remove(ripple)) return;
        c.dispose();
        image!.dispose();
        setState(() {});
      }),
    );
  }

  @override
  void dispose() {
    for (final Timer t in _timers) {
      t.cancel();
    }
    _timers.clear();
    for (final _Ripple r in _ripples) {
      r.controller.dispose();
      r.image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _level = Motion.levelOf(context);
    final Curve curve = _level == MotionLevel.subtle
        ? Motion.themeRevealSubtleCurve
        : Motion.themeRevealCurve;
    return _RippleScope(
      handle: this,
      child: RepaintBoundary(
        key: _boundary,
        child: Stack(
          fit: StackFit.passthrough,
          children: <Widget>[
            widget.child,
            for (final _Ripple r in _ripples)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _RipplePainter(
                      r,
                      off: _level == MotionLevel.off,
                      curve: curve,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RipplePainter extends CustomPainter {
  _RipplePainter(this.r, {required this.off, required this.curve})
    : super(repaint: r.controller);

  final _Ripple r;
  final bool off;
  final Curve curve;

  @override
  void paint(Canvas canvas, Size size) {
    final double t = r.controller.value;
    final Rect src = Rect.fromLTWH(
      0,
      0,
      r.image.width.toDouble(),
      r.image.height.toDouble(),
    );
    final Rect dst = Offset.zero & size;
    if (off) {
      canvas.drawImageRect(
        r.image,
        src,
        dst,
        Paint()..color = Color.fromRGBO(0, 0, 0, 1 - t),
      );
      return;
    }
    final Offset c = r.center;
    final double far = math.max(
      math.max((c - dst.topLeft).distance, (c - dst.topRight).distance),
      math.max((c - dst.bottomLeft).distance, (c - dst.bottomRight).distance),
    );
    final double radius = far * curve.transform(t);
    final Path hole = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(dst)
      ..addOval(Rect.fromCircle(center: c, radius: radius));
    canvas.save();
    canvas.clipPath(hole);
    canvas.drawImageRect(r.image, src, dst, Paint());
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RipplePainter oldPainter) =>
      oldPainter.r != r || oldPainter.off != off || oldPainter.curve != curve;
}
