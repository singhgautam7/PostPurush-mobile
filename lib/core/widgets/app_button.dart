import 'package:flutter/material.dart';

import '../motion/motion.dart';
import '../theme/app_theme.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'cards.dart';
import 'dashed_border.dart';

/// Button emphasis variants aligned with Kuber plus PostPurush's `text`.
enum AppButtonType {
  primary,
  secondary,
  outlined,
  dotted,
  danger,
  text,
  muted;

  static const AppButtonType outline = AppButtonType.outlined;
}

/// Stadium button (`56dp` large / `40dp` compact) with tactile spring corner
/// morph (`28->12` large, `20->8` compact), `12%/38%` disabled states, and
/// [ShapeLoader] loading state.
class AppButton extends StatelessWidget {
  const AppButton({
    required this.label,
    required this.onPressed,
    this.type = AppButtonType.primary,
    this.icon,
    this.fullWidth = false,
    this.compact = false,
    this.filledIcon = false,
    this.iconTrails = false,
    this.width,
    this.height,
    this.padding,
    this.isLoading = false,
    this.filled = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonType type;
  final IconData? icon;
  final bool fullWidth;
  final bool compact;
  final bool filledIcon;
  final bool iconTrails;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final bool isLoading;
  final bool filled;

  static const double _large = 56;
  static const double _small = 40;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final bool large = !compact;
    final double h = height ?? (large ? _large : _small);
    final bool disabled = onPressed == null || isLoading;
    final bool opacityDisable =
        disabled && !isLoading && filledIcon && type == AppButtonType.primary;

    final Color zero = c.surface.withValues(alpha: 0);
    var (Color bg, Color fg, BorderSide side) = switch (type) {
      AppButtonType.primary => (c.primary, c.onPrimary, BorderSide.none),
      AppButtonType.secondary => (
        c.primaryContainer,
        c.onPrimaryContainer,
        BorderSide.none,
      ),
      AppButtonType.outlined => (
        zero,
        c.onSurface,
        BorderSide(color: c.outline),
      ),
      AppButtonType.danger => filled
          ? (c.danger, c.onPrimary, BorderSide.none)
          : (c.dangerContainer, c.onDangerContainer, BorderSide.none),
      AppButtonType.dotted => (
        zero,
        c.onSurfaceVariant,
        BorderSide.none,
      ),
      AppButtonType.text => (zero, c.accent, BorderSide.none),
      AppButtonType.muted => (
        zero,
        c.onSurfaceMuted,
        BorderSide.none,
      ),
    };

    if (disabled && !isLoading && !opacityDisable) {
      final bool hollow =
          type == AppButtonType.outlined ||
          type == AppButtonType.dotted ||
          type == AppButtonType.text ||
          type == AppButtonType.muted;
      bg = hollow ? zero : c.onSurface.withValues(alpha: 0.12);
      fg = c.onSurface.withValues(alpha: 0.38);
      if (type == AppButtonType.outlined) {
        side = BorderSide(color: c.onSurface.withValues(alpha: 0.12));
      }
    }

    final TextStyle textStyle = (large ? AppType.buttonLarge : AppType.buttonSmall)
        .copyWith(color: fg);
    final Widget iconWidget = filledIcon && type == AppButtonType.primary
        ? Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            child: Icon(icon, size: 15, color: bg),
          )
        : Icon(icon, size: 20, color: fg);

    final Widget content = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (isLoading)
          SizedBox(
            width: 20,
            height: 20,
            child: ShapeLoader(size: 20, color: fg),
          )
        else if (icon != null && !iconTrails) ...<Widget>[
          iconWidget,
          const SizedBox(width: 8),
        ],
        if (isLoading) const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            style: textStyle,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ),
        if (!isLoading && icon != null && iconTrails) ...<Widget>[
          const SizedBox(width: 8),
          iconWidget,
        ],
      ],
    );

    final Duration fade = Motion.levelOf(context) == MotionLevel.off
        ? Motion.fxInstant
        : Motion.fxFast;
    final double hPad =
        type == AppButtonType.text
            ? Space.md
            : (large && (width == null || width! >= 120) ? 24 : 16);
    final EdgeInsetsGeometry pad = padding ?? EdgeInsets.symmetric(horizontal: hPad);

    final Widget button = Pressable(
      kind: PressKind.button,
      enabled: !disabled,
      haptic: false,
      restRadius: h / 2,
      pressedRadius: large ? 12 : 8,
      builder: (BuildContext context, double radius, double _) {
        final RoundedRectangleBorder shape = RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: side,
        );
        Widget b = ConstrainedBox(
          constraints: BoxConstraints(minHeight: h),
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: bg),
            duration: fade,
            curve: Motion.curveEffects,
            builder: (BuildContext context, Color? color, Widget? child) =>
                Material(
                  color: color,
                  animationDuration: Duration.zero,
                  shape: shape,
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
                    child: Padding(padding: pad, child: child),
                  ),
                ),
            child: Center(widthFactor: 1, heightFactor: 1, child: content),
          ),
        );
        if (type == AppButtonType.dotted) {
          b = CustomPaint(
            foregroundPainter: DashedBorderPainter(c.outline, radius: radius),
            child: b,
          );
        }
        return opacityDisable ? Opacity(opacity: 0.38, child: b) : b;
      },
    );

    return Semantics(
      button: true,
      enabled: !disabled,
      child: SizedBox(
        width: fullWidth ? double.infinity : width,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: h),
          child: button,
        ),
      ),
    );
  }
}

/// Borderless full-width accent row that closes a group: "Add header",
/// "Add parameter", "Add variable", "New folder".
class AddRowButton extends StatelessWidget {
  const AddRowButton({
    required this.label,
    required this.onPressed,
    this.icon = Icons.add_rounded,
    this.padding = const EdgeInsets.symmetric(horizontal: Space.lg),
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData icon;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        enableFeedback: false,
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        customBorder: const InsetRowBorder(
          4,
          BorderRadius.all(Radius.circular(16)),
        ),
        overlayColor: rowPressedLayer(c),
        onTap: onPressed == null
            ? null
            : () {
                AppHaptics.tick();
                onPressed!();
              },
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: padding,
          alignment: Alignment.centerLeft,
          child: Row(
            spacing: Space.sm,
            children: <Widget>[
              Icon(icon, size: IconSpec.size, color: c.accent),
              Text(
                label,
                style: AppType.titleMedium.copyWith(color: c.accent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-width primary CTA for bottom bars and form pages.
class PrimaryActionButton extends StatelessWidget {
  const PrimaryActionButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;

  @override
  Widget build(BuildContext context) => AppButton(
    label: label,
    icon: icon,
    onPressed: onPressed,
    isLoading: isLoading,
    fullWidth: true,
  );
}
