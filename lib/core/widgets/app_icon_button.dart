import 'package:flutter/material.dart';

import '../motion/motion.dart';
import '../theme/app_theme.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import 'app_tooltip.dart';

enum AppIconButtonKind { standard, tonal, filled, plain, danger }

/// Standard `40dp` circular icon button inside at least a `48dp` hit target.
///
/// Morphs circle -> `12dp` squircle on press with subtle press tinting, swap
/// transitions (`_IconSwap`), and full accessibility semantics.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    required this.onPressed,
    required this.semanticLabel,
    this.icon,
    this.child,
    this.kind,
    this.size = IconSpec.button,
    this.glyphSize = IconSpec.small,
    this.targetSize,
    this.tooltip,
    this.filled = true,
    this.active = false,
    this.tint,
    this.background,
    this.badge = false,
    this.onLongPress,
    this.iconTurns,
    super.key,
  }) : assert(icon != null || child != null);

  final IconData? icon;
  final Widget Function(Color color)? child;
  final VoidCallback? onPressed;
  final String semanticLabel;
  final AppIconButtonKind? kind;
  final double size;
  final double glyphSize;
  final double? targetSize;
  final String? tooltip;
  final bool filled;
  final bool active;
  final Color? tint;
  final Color? background;
  final bool badge;
  final VoidCallback? onLongPress;
  final double? iconTurns;

  AppIconButtonKind get _kind =>
      kind ??
      (active
          ? AppIconButtonKind.tonal
          : (filled ? AppIconButtonKind.standard : AppIconButtonKind.plain));

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final bool disabled = onPressed == null;
    final AppIconButtonKind k = _kind;
    final (Color kindBg, Color kindFg) = switch (k) {
      AppIconButtonKind.standard => (c.surfaceContainerHigh, c.onSurface),
      AppIconButtonKind.tonal => (c.primaryContainer, c.onPrimaryContainer),
      AppIconButtonKind.filled => (c.primary, c.onPrimary),
      AppIconButtonKind.plain => (c.surface.withValues(alpha: 0), c.onSurfaceVariant),
      AppIconButtonKind.danger => (c.dangerContainer, c.onDangerContainer),
    };
    final Color bg = background ?? kindBg;
    final Color glyph = tint ?? kindFg;
    final double target =
        targetSize ?? (size < IconSpec.tapTarget ? IconSpec.tapTarget : size);
    final MotionLevel level = Motion.levelOf(context);
    final bool off = level == MotionLevel.off;
    final Color pressedBg = Color.alphaBlend(
      c.onSurface.withValues(alpha: 0.08),
      bg,
    );

    Widget glyphWidget(Color color) => child != null
        ? child!(color)
        : _IconSwap(icon: icon!, size: glyphSize, color: color);

    final Widget button = SizedBox(
      width: target,
      height: target,
      child: Center(
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            AnimatedOpacity(
              opacity: disabled ? 0.38 : 1,
              duration: off ? Motion.fxInstant : Motion.fxFast,
              curve: Motion.curveEffects,
              child: Pressable(
                kind: PressKind.iconButton,
                enabled: !disabled,
                haptic: false,
                restRadius: size / 2,
                builder:
                    (BuildContext context, double radius, double pressed) =>
                        Material(
                          color:
                              k == AppIconButtonKind.standard &&
                                  background == null &&
                                  level == MotionLevel.expressive
                              ? Color.lerp(bg, pressedBg, pressed.clamp(0.0, 1.0))
                              : bg,
                          animationDuration: Duration.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(radius),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            enableFeedback: false,
                            splashFactory: NoSplash.splashFactory,
                            onTap: disabled
                                ? null
                                : () {
                                    AppHaptics.tick();
                                    onPressed?.call();
                                  },
                            onLongPress: onLongPress == null
                                ? null
                                : () {
                                    AppHaptics.longPress();
                                    onLongPress!();
                                  },
                            child: SizedBox(
                              width: size,
                              height: size,
                              child: Center(
                                child: iconTurns == null
                                    ? glyphWidget(glyph)
                                    : Builder(
                                        builder: (BuildContext context) {
                                          final SpringCurve sc = Motion.spatialCurve(
                                            level,
                                            Motion.fastCurve,
                                          );
                                          return AnimatedRotation(
                                            turns: iconTurns!,
                                            duration: off
                                                ? Duration.zero
                                                : sc.settle,
                                            curve: sc.clamped,
                                            child: glyphWidget(glyph),
                                          );
                                        },
                                      ),
                              ),
                            ),
                          ),
                        ),
              ),
            ),
            if (badge)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: c.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.surface, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: !disabled,
      label: semanticLabel,
      onTap: onPressed,
      onLongPress: onLongPress,
      excludeSemantics: true,
      child: onLongPress == null
          ? AppTooltip(message: tooltip ?? semanticLabel, child: button)
          : button,
    );
  }
}

class _IconSwap extends StatelessWidget {
  const _IconSwap({
    required this.icon,
    required this.size,
    required this.color,
  });

  final IconData icon;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final MotionLevel level = Motion.levelOf(context);
    final bool expressive = level == MotionLevel.expressive;
    return AnimatedSwitcher(
      duration: expressive
          ? Motion.fastCurve.settle
          : (level == MotionLevel.off ? Motion.fxInstant : Motion.fxFast),
      reverseDuration: Motion.fxInstant,
      switchInCurve: expressive ? Motion.fastCurve : Curves.linear,
      switchOutCurve: Curves.linear,
      transitionBuilder: (Widget child, Animation<double> anim) {
        final Widget fade = FadeTransition(opacity: anim, child: child);
        if (!expressive) return fade;
        return ScaleTransition(
          scale: anim.drive(Tween<double>(begin: 0.6, end: 1.0)),
          child: fade,
        );
      },
      child: Icon(icon, key: ValueKey<IconData>(icon), size: size, color: color),
    );
  }
}
