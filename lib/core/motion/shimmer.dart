import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/tokens.dart';
import 'motion_level.dart';

/// Shared shimmer sweep phase (`0..1` over `1200 ms`). Only active while at
/// least one [ShimmerBox] is mounted at [MotionLevel.expressive].
class ShimmerClock {
  ShimmerClock._();

  static final ShimmerClock instance = ShimmerClock._();
  static const Duration period = Duration(milliseconds: 1200);

  final ValueNotifier<double> phase = ValueNotifier<double>(0);
  Ticker? _ticker;
  int _users = 0;

  void acquire() {
    if (_users++ > 0) return;
    _ticker = Ticker(
      (Duration elapsed) => phase.value =
          (elapsed.inMicroseconds % period.inMicroseconds) /
          period.inMicroseconds,
    )..start();
  }

  void release() {
    if (_users == 0) return;
    if (--_users > 0) return;
    _ticker?.dispose();
    _ticker = null;
  }
}

/// Rounded skeleton block painted directly in its own [RepaintBoundary] (zero
/// `saveLayer`). Sweeps at Expressive; static at Subtle and Off.
class ShimmerBox extends StatefulWidget {
  const ShimmerBox({
    required this.radius,
    required this.base,
    required this.highlight,
    this.width,
    this.height,
    super.key,
  });

  final double? width;
  final double? height;
  final double radius;
  final Color base;
  final Color highlight;

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox> {
  bool _on = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool want = Motion.levelOf(context) == MotionLevel.expressive;
    if (want == _on) return;
    _on = want;
    if (want) {
      ShimmerClock.instance.acquire();
    } else {
      ShimmerClock.instance.release();
    }
  }

  @override
  void dispose() {
    if (_on) ShimmerClock.instance.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _ShimmerPainter(
        on: _on,
        radius: widget.radius,
        base: widget.base,
        highlight: widget.highlight,
        phase: ShimmerClock.instance.phase,
      ),
      child: SizedBox(width: widget.width, height: widget.height),
    ),
  );
}

class _ShimmerPainter extends CustomPainter {
  _ShimmerPainter({
    required this.on,
    required this.radius,
    required this.base,
    required this.highlight,
    required this.phase,
  }) : super(repaint: on ? phase : null);

  final bool on;
  final double radius;
  final Color base;
  final Color highlight;
  final ValueNotifier<double> phase;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    final RRect rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final Paint paint = Paint()..color = base;
    if (on && size.width > 0) {
      final double dx = (phase.value * 2 - 1) * size.width;
      paint.shader = LinearGradient(
        colors: <Color>[base, highlight, base],
        stops: const <double>[0.25, 0.5, 0.75],
      ).createShader(Rect.fromLTWH(dx, 0, size.width, size.height));
    }
    canvas.drawRRect(rr, paint);
  }

  @override
  bool shouldRepaint(_ShimmerPainter oldWidget) =>
      oldWidget.on != on ||
      oldWidget.radius != radius ||
      oldWidget.base != base ||
      oldWidget.highlight != highlight;
}
