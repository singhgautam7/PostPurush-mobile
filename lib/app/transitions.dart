import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/motion/motion.dart';
import '../core/theme/tokens.dart';

/// Push page transition aligned with Kuber:
/// - Normal routes use Material 3's [ZoomPageTransitionsBuilder] (crisp scale
///   + fade + predictive back), dropping to an instant cross-fade under
///   [MotionLevel.off].
/// - [slideUp] (used for the Add Request workspace) slides up from the bottom
///   on `Curves.easeOutCubic`, matching Kuber's Add Transaction transition.
CustomTransitionPage<T> appPage<T>({
  required Widget child,
  required GoRouterState state,
  bool slideUp = false,
}) {
  return CustomTransitionPage<T>(
    key: state.pageKey,
    child: child,
    transitionDuration: slideUp
        ? const Duration(milliseconds: 300)
        : Motion.containerTransform,
    reverseTransitionDuration: slideUp
        ? const Duration(milliseconds: 250)
        : Motion.containerTransform,
    transitionsBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondary,
          Widget child,
        ) {
          final MotionLevel level = Motion.levelOf(context);
          if (level == MotionLevel.off) {
            final Animation<double> instant = CurvedAnimation(
              parent: animation,
              curve: const Interval(0, 0.375, curve: Curves.linear),
            );
            return FadeTransition(opacity: instant, child: child);
          }
          if (slideUp) {
            final Offset begin = level == MotionLevel.subtle
                ? const Offset(0, 0.25)
                : const Offset(0, 1);
            final Animation<double> curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            return SlideTransition(
              position: Tween<Offset>(
                begin: begin,
                end: Offset.zero,
              ).animate(curved),
              child: FadeTransition(
                opacity: level == MotionLevel.subtle
                    ? curved
                    : kAlwaysCompleteAnimation,
                child: child,
              ),
            );
          }
          return const ZoomPageTransitionsBuilder().buildTransitions(
            ModalRoute.of(context)! as PageRoute<dynamic>,
            context,
            animation,
            secondary,
            child,
          );
        },
  );
}

/// Material's shared-axis Z, written out rather than pulled in: the package
/// would be one dependency for two tweens, and this way the curves come from
/// the token layer like everything else.
class SharedAxisTransition extends StatelessWidget {
  const SharedAxisTransition({
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
    super.key,
  });

  /// This page arriving.
  final Animation<double> animation;

  /// The page above it arriving, which pushes this one away.
  final Animation<double> secondaryAnimation;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final MotionLevel level = Motion.levelOf(context);
    if (level == MotionLevel.off) {
      // Complete cross-fade within 90 ms (Motion.fxInstant) without movement.
      final Animation<double> instant = CurvedAnimation(
        parent: animation,
        curve: const Interval(0, 0.375, curve: Curves.linear),
      );
      return FadeTransition(opacity: instant, child: child);
    }
    final bool subtle = level == MotionLevel.subtle;
    final Animation<double> incoming = CurvedAnimation(
      parent: animation,
      curve: Motion.decelerate,
      reverseCurve: Curves.easeInCubic,
    );
    final Animation<double> outgoing = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Motion.decelerate,
      reverseCurve: Curves.easeInCubic,
    );

    return FadeTransition(
      // The outgoing page fades out over the first half, so the two never both
      // sit at full opacity and the change never looks like a dissolve.
      opacity: Tween<double>(begin: 1, end: 0).animate(outgoing),
      child: ScaleTransition(
        scale: Tween<double>(begin: 1, end: subtle ? 1.03 : 1.06).animate(outgoing),
        child: FadeTransition(
          opacity: incoming,
          child: ScaleTransition(
            scale: Tween<double>(begin: subtle ? 0.96 : 0.92, end: 1).animate(incoming),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A cross-fade for a region whose contents change in place: a pane swapping,
/// a list becoming an empty state, a figure being recomputed.
///
/// One wrapper so every such change has the same timing, and so none of them
/// is a hard cut.
class AppSwitcher extends StatelessWidget {
  const AppSwitcher({
    required this.child,
    this.duration,
    this.alignment = Alignment.topCenter,
    super.key,
  });

  /// Needs a `key` that changes when the content does, or nothing animates.
  final Widget child;
  final Duration? duration;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.of(context, duration ?? Motion.lensSwap),
    switchInCurve: Motion.curveOf(context, Motion.decelerate),
    switchOutCurve: Motion.curveOf(context, Motion.decelerate),
    // The default lays the outgoing child on top of the incoming one, which
    // reads as a smear when both are full-width lists.
    layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
      alignment: alignment,
      children: <Widget>[
        for (final Widget old in previous) old,
        ?current,
      ],
    ),
    transitionBuilder: (Widget child, Animation<double> value) {
      final MotionLevel level = Motion.levelOf(context);
      if (level == MotionLevel.off) {
        return FadeTransition(opacity: value, child: child);
      }
      final double shift = level == MotionLevel.subtle ? 0.01 : 0.02;
      return FadeTransition(
        opacity: value,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: Offset(0, shift),
            end: Offset.zero,
          ).animate(value),
          child: child,
        ),
      );
    },
    child: child,
  );
}

/// Slides a region in from the bottom and fades it, for something that appears
/// beside what is already there: the dock, an inline error, a strip.
class AppReveal extends StatelessWidget {
  const AppReveal({
    required this.visible,
    required this.child,
    this.duration,
    this.from = const Offset(0, 0.25),
    super.key,
  });

  final bool visible;
  final Widget child;
  final Duration? duration;

  /// Where it comes from, as a fraction of its own size.
  final Offset from;

  @override
  Widget build(BuildContext context) {
    final Duration length = Motion.of(context, duration ?? Motion.sheet);
    return AnimatedSlide(
      offset: visible ? Offset.zero : from,
      duration: length,
      curve: Motion.curveOf(context, Motion.decelerate),
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: length,
        curve: Motion.curveOf(context, Motion.decelerate),
        child: IgnorePointer(ignoring: !visible, child: child),
      ),
    );
  }
}
