import 'package:flutter/animation.dart';
import 'package:flutter/physics.dart';

/// A [Curve] sampling [spring] from 0 to 1 and settling by t = 1 for implicit
/// animations. Construct once per static spring token, never in `build()`.
class SpringCurve extends Curve {
  SpringCurve(this.spring) : _sim = SpringSimulation(spring, 0, 1, 0);

  final SpringDescription spring;
  final SpringSimulation _sim;

  /// Time until the spring settles within 0.1%.
  late final Duration settle = () {
    double t = 0.0;
    while (t < 2.0 && !_sim.isDone(t)) {
      t += 0.005;
    }
    return Duration(milliseconds: (t * 1000).round());
  }();

  /// Clamped 0..1 variant for widths, heights, and layout factors.
  late final ClampedSpringCurve clamped = ClampedSpringCurve(this);

  @override
  double transformInternal(double t) =>
      _sim.x(t * settle.inMilliseconds / 1000.0);
}

/// Clamped 0..1 wrapper over [SpringCurve].
class ClampedSpringCurve extends Curve {
  const ClampedSpringCurve(this.inner);

  final SpringCurve inner;

  Duration get settle => inner.settle;

  @override
  double transformInternal(double t) => inner.transform(t).clamp(0.0, 1.0);
}

/// Retargets an `AnimationController.unbounded` from its current position and
/// velocity to [target], snapping cleanly at rest.
extension SpringTo on AnimationController {
  TickerFuture springTo(double target, SpringDescription spring) {
    final TickerFuture future = animateWith(
      SpringSimulation(spring, value, target, velocity),
    );
    future.then((_) {
      if (!isAnimating) value = target;
    });
    return future;
  }
}
