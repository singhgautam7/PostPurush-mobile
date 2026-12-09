import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'motion_level.dart';

/// Skeleton (or loader) to content cross-fade with optional expressive shrink-out
/// exit on the outgoing placeholder.
class SkeletonCrossFade extends StatefulWidget {
  const SkeletonCrossFade({
    required this.loading,
    required this.placeholder,
    required this.child,
    this.shrinkOut = false,
    super.key,
  });

  final bool loading;
  final Widget placeholder;
  final Widget child;
  final bool shrinkOut;

  @override
  State<SkeletonCrossFade> createState() => _SkeletonCrossFadeState();
}

class _SkeletonCrossFadeState extends State<SkeletonCrossFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: widget.loading ? 0 : 1,
  )..addStatusListener((_) => setState(() {}));

  @override
  void didUpdateWidget(SkeletonCrossFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loading == widget.loading) return;
    final bool off = Motion.levelOf(context) == MotionLevel.off;
    _controller.animateTo(
      widget.loading ? 0 : 1,
      duration: off ? Motion.fxInstant : Motion.fxDefault,
      curve: Motion.curveEffects,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool shrink =
        widget.shrinkOut && Motion.levelOf(context) == MotionLevel.expressive;
    final bool showChild = !widget.loading || _controller.value > 0;
    final bool showPlaceholder = widget.loading || _controller.value < 1;

    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, _) {
        final double t = _controller.value;
        final double out = shrink
            ? (1 -
                      t *
                          (Motion.fxDefault.inMilliseconds /
                              Motion.fxInstant.inMilliseconds))
                  .clamp(0.0, 1.0)
            : 1 - t;
        return Stack(
          alignment: Alignment.topCenter,
          children: <Widget>[
            if (showPlaceholder)
              KeyedSubtree(
                key: const ValueKey<String>('placeholder'),
                child: IgnorePointer(
                  ignoring: !widget.loading,
                  child: Opacity(
                    opacity: out,
                    child: shrink
                        ? Transform.scale(
                            scale: 0.8 + 0.2 * out,
                            child: widget.placeholder,
                          )
                        : widget.placeholder,
                  ),
                ),
              ),
            if (showChild)
              KeyedSubtree(
                key: const ValueKey<String>('content'),
                child: Opacity(opacity: t, child: widget.child),
              ),
          ],
        );
      },
    );
  }
}
