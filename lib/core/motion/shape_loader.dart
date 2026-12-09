import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_theme.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import 'motion_level.dart';
import 'spring_curve.dart';

/// M3 Expressive loading indicator: cycles through 7 morphing polygons on
/// `springDefault` (650 ms per step, 1.6 s rotation) at Expressive, rotates
/// Cookie 9 only at Subtle, and renders a static Cookie 9 at Off with no ticker.
class ShapeLoader extends StatefulWidget {
  const ShapeLoader({
    this.size = 48,
    this.contained = false,
    this.color,
    super.key,
  });

  final double size;
  final bool contained;
  final Color? color;

  @override
  State<ShapeLoader> createState() => _ShapeLoaderState();
}

const int _n = 72;
const int _morphMs = 650;
const int _turnMs = 1600;
const int _staticShape = 1;

final List<Float32List> _radii = () {
  double pentagon(double th) {
    const double s = 2 * math.pi / 5;
    final double m = ((th + math.pi / 2) % s + s) % s - s / 2;
    return 0.72 * math.cos(math.pi / 5) / math.cos(m) + 0.28;
  }

  double ellipse(double th, double b, double rot) {
    final double q = th + rot;
    return 1 /
        math.sqrt(math.pow(math.cos(q), 2) + math.pow(math.sin(q) / b, 2));
  }

  final List<double Function(double)> funcs = <double Function(double)>[
    (double th) => 1 + 0.07 * math.cos(10 * th),
    (double th) => 1 + 0.09 * math.cos(9 * th),
    pentagon,
    (double th) => ellipse(th, 0.6, -math.pi / 4),
    (double th) => 1 + 0.05 * math.cos(8 * th),
    (double th) => 1 + 0.13 * math.cos(4 * th),
    (double th) => ellipse(th, 0.78, math.pi / 4),
  ];

  return <Float32List>[
    for (final double Function(double) fn in funcs)
      () {
        final Float32List r = Float32List(_n);
        double maxR = 0.0;
        for (int i = 0; i < _n; i++) {
          r[i] = fn(i / _n * 2 * math.pi);
          maxR = math.max(maxR, r[i]);
        }
        for (int i = 0; i < _n; i++) {
          r[i] /= maxR;
        }
        return r;
      }(),
  ];
}();

final Float32List _cos = Float32List.fromList(<double>[
  for (int i = 0; i < _n; i++) math.cos(i / _n * 2 * math.pi),
]);
final Float32List _sin = Float32List.fromList(<double>[
  for (int i = 0; i < _n; i++) math.sin(i / _n * 2 * math.pi),
]);

class _ShapeLoaderState extends State<ShapeLoader>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<Duration> _t = ValueNotifier<Duration>(Duration.zero);
  late final Ticker _ticker = createTicker(
    (Duration d) => _t.value = d,
  );
  MotionLevel _level = MotionLevel.off;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _level = Motion.levelOf(context);
    if (_level == MotionLevel.off) {
      if (_ticker.isActive) _ticker.stop();
      _t.value = Duration.zero;
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final bool contained = widget.contained;
    final Color fg = contained
        ? c.onPrimaryContainer
        : (widget.color ?? c.accent);
    final double s = widget.size;
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: s,
        child: CustomPaint(
          painter: _ShapePainter(
            t: _t,
            level: _level,
            color: fg,
            circle: contained ? c.primaryContainer : null,
            shapeSize: s * (contained ? 30 / 48 : 38 / 48),
          ),
        ),
      ),
    );
  }
}

class _ShapePainter extends CustomPainter {
  _ShapePainter({
    required this.t,
    required this.level,
    required this.color,
    required this.circle,
    required this.shapeSize,
  }) : super(repaint: t);

  final ValueNotifier<Duration> t;
  final MotionLevel level;
  final Color color;
  final Color? circle;
  final double shapeSize;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    if (circle != null) {
      canvas.drawCircle(center, size.width / 2, Paint()..color = circle!);
    }
    final double ms = t.value.inMicroseconds / 1000;
    final Float32List from;
    final Float32List to;
    double p = 0.0;
    double rot = 0.0;
    if (level == MotionLevel.expressive) {
      final int k = ms ~/ _morphMs;
      from = _radii[k % 7];
      to = _radii[(k + 1) % 7];
      final double local = (ms - k * _morphMs) / 1000;
      p = _morph.x(local);
    } else {
      from = to = _radii[_staticShape];
    }
    if (level != MotionLevel.off) {
      rot = 2 * math.pi * (ms % _turnMs) / _turnMs;
    }
    final double r = shapeSize / 2.1;
    final Path path = Path();
    final double cr = math.cos(rot);
    final double sr = math.sin(rot);
    for (int i = 0; i < _n; i++) {
      final double rad = (from[i] + (to[i] - from[i]) * p) * r;
      final double x = _cos[i] * rad;
      final double y = _sin[i] * rad;
      final double px = center.dx + x * cr - y * sr;
      final double py = center.dy + x * sr + y * cr;
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_ShapePainter oldWidget) =>
      oldWidget.level != level ||
      oldWidget.color != color ||
      oldWidget.circle != circle ||
      oldWidget.shapeSize != shapeSize;
}

final _MorphSim _morph = _MorphSim();

class _MorphSim {
  final SpringCurve _s = Motion.defaultCurve;

  double x(double seconds) => _s.transform(
    (seconds * 1000 / _s.settle.inMilliseconds).clamp(0.0, 1.0),
  );
}
