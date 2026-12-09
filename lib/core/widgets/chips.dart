import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';

import '../models/api_response.dart';
import '../models/http_method.dart';
import '../motion/motion.dart';
import '../theme/app_theme.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// Method badge foreground/background colors derived in OKLCh per tone.
extension MethodColors on AppColors {
  Color methodFg(HttpMethod m) =>
      m.hue == null ? onSurfaceVariant : hue(m.hue!);

  Color methodBg(HttpMethod m) =>
      m.hue == null ? surfaceContainerHigh : hueContainer(m.hue!);
}

/// Method badge chip (`GET`, `POST`, `QUERY`, ...).
class MethodChip extends StatelessWidget {
  const MethodChip(this.method, {this.width = 60, this.height = 22, super.key});

  const MethodChip.auto(this.method, {super.key}) : width = null, height = 22;

  const MethodChip.large(this.method, {super.key}) : width = 76, height = 26;

  final HttpMethod method;
  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      padding: width == null
          ? const EdgeInsets.symmetric(horizontal: 6)
          : EdgeInsets.zero,
      decoration: BoxDecoration(
        color: c.methodBg(method),
        borderRadius: Radii.chipR,
      ),
      child: Text(
        method.label,
        style: (height >= 26 ? AppType.monoChip : AppType.monoLabelStrong)
            .copyWith(color: c.methodFg(method)),
      ),
    );
  }
}

/// HTTP response status pill with dot indicator (colour never sole signal).
class StatusChip extends StatelessWidget {
  const StatusChip({
    required this.status,
    required this.reasonPhrase,
    this.arrived = true,
    super.key,
  });

  StatusChip.of(ApiResponse response, {super.key})
    : status = response.statusCode,
      reasonPhrase = response.reasonPhrase,
      arrived = response.arrived;

  final int status;
  final String reasonPhrase;
  final bool arrived;

  static (Color dot, Color fill, Color text) rolesFor(
    AppColors c,
    int status, {
    required bool arrived,
  }) {
    if (!arrived) {
      return (c.danger, c.surface.withValues(alpha: 0), c.onDangerContainer);
    }
    if (status >= 500) {
      return (c.danger, c.dangerContainer, c.onDangerContainer);
    }
    if (status >= 400) {
      return (
        c.hue(AppColors.catHues[3]),
        c.hueContainer(AppColors.catHues[3]),
        c.onSurface,
      );
    }
    if (status >= 300) {
      return (
        c.hue(AppColors.catHues[1]),
        c.hueContainer(AppColors.catHues[1]),
        c.onSurface,
      );
    }
    if (status >= 200) {
      return (c.success, c.successContainer, c.onSuccessContainer);
    }
    return (c.onSurfaceVariant, c.surfaceContainerHigh, c.onSurface);
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final (Color dot, Color fill, Color text) = rolesFor(
      c,
      status,
      arrived: arrived,
    );
    final String label = arrived
        ? (reasonPhrase.trim().isEmpty ? '$status' : '$status $reasonPhrase')
        : 'No response';
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: Radii.fullR,
        border: arrived ? null : Border.all(color: c.danger),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: <Widget>[
          if (arrived)
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
          Text(
            label,
            style: AppType.monoTabular.copyWith(
              color: text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

const double kSelectedChipRadius = Radii.squircle;

WidgetStateProperty<Color?> pressedLayer(AppColors c) =>
    WidgetStateProperty.resolveWith<Color?>(
      (Set<WidgetState> s) => s.contains(WidgetState.pressed)
          ? c.onSurface.withValues(alpha: 0.1)
          : null,
    );

Duration _selectDuration(MotionLevel level) =>
    level == MotionLevel.off ? Duration.zero : Motion.fxFast;

/// Filter or action pill chip matching Kuber (`KuberChip`): `32dp` visual
/// pill centered in a `48dp` tall hit region when tappable, `12dp` selected
/// squircle morph, alpha-0 fade using target fill (Part N1), zero splash.
class PillChip extends StatelessWidget {
  const PillChip({
    required this.label,
    this.onTap,
    this.selected = false,
    this.icon,
    this.showCheck = false,
    this.count,
    this.showCountWhenSelectedOnly = false,
    this.trailing,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final IconData? icon;
  final bool showCheck;
  final int? count;
  final bool showCountWhenSelectedOnly;
  final Widget? trailing;

  /// Vertical spacing for `Wrap`s of tappable chips so visual gap equals `Space.sm`.
  static const double runSpacing = Space.sm - (IconSpec.tapTarget - 32);

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final MotionLevel level = Motion.levelOf(context);
    final bool sel = selected;
    final bool off = level == MotionLevel.off;
    final bool showCount = count != null && (!showCountWhenSelectedOnly || sel);
    final SpringCurve shapeC = Motion.spatialCurve(level, Motion.fastCurve);
    final SpringCurve checkC = Motion.spatialCurve(level, Motion.standardCurve);
    final Duration fade = off ? Motion.fxInstant : Motion.fxFast;
    final bool tappable = onTap != null;

    Widget body(double k) => Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: EdgeInsets.symmetric(
        horizontal: Space.md + 2 - (showCheck ? 4 * k : 0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (showCheck)
            ClipRect(
              child: Align(
                alignment: Alignment.centerLeft,
                widthFactor: k,
                child: Opacity(
                  opacity: k.clamp(0.0, 1.0),
                  child: Padding(
                    padding: const EdgeInsets.only(right: Space.sm),
                    child: Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: c.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
            )
          else if (icon != null)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Icon(
                icon,
                size: 16,
                color: sel ? c.onPrimaryContainer : c.iconMuted,
              ),
            ),
          AnimatedWeight(
            label,
            isActive: sel,
            rest: 500,
            active: 650,
            restColor: c.onSurfaceVariant,
            style: AppType.chipLabel.copyWith(color: c.onPrimaryContainer),
          ),
          if (count != null)
            TweenAnimationBuilder<double>(
              tween: Tween<double>(end: showCount ? 1 : 0),
              duration: off ? Duration.zero : Motion.standardCurve.settle,
              curve: Motion.standardCurve.clamped,
              builder: (BuildContext context, double factor, Widget? child) =>
                  factor <= 0.001
                  ? const SizedBox.shrink()
                  : ClipRect(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: factor,
                        child: Opacity(opacity: factor.clamp(0, 1), child: child),
                      ),
                    ),
              child: Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: sel ? c.surface : c.surfaceContainerHigh,
                    borderRadius: Radii.fullR,
                  ),
                  child: Text(
                    '$count',
                    style: AppType.monoLabel.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: sel ? c.onPrimaryContainer : c.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 6),
            trailing!,
          ],
        ],
      ),
    );

    Widget chip = Pressable(
      kind: PressKind.chip,
      enabled: tappable,
      morphCorners: false,
      haptic: false,
      builder: (BuildContext context, double _, double _) =>
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: sel ? 1 : 0),
            duration: off ? Duration.zero : shapeC.settle,
            curve: shapeC.clamped,
            builder: (BuildContext context, double sq, Widget? child) =>
                TweenAnimationBuilder<Color?>(
                  tween: ColorTween(
                    end: c.primaryContainer.withValues(alpha: sel ? 1 : 0),
                  ),
                  duration: fade,
                  curve: Motion.curveEffects,
                  builder: (BuildContext context, Color? fill, Widget? child) =>
                      Material(
                        color: fill,
                        animationDuration: Duration.zero,
                        shape: _chipShape(sq, c.outline, sel),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          enableFeedback: false,
                          splashFactory: NoSplash.splashFactory,
                          overlayColor: pressedLayer(c),
                          excludeFromSemantics: true,
                          onTap: tappable
                              ? () {
                                  if (!sel) AppHaptics.tick();
                                  onTap!();
                                }
                              : null,
                          child: child,
                        ),
                      ),
                  child: child,
                ),
            child: showCheck
                ? TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: sel ? 1 : 0),
                    duration: off ? Duration.zero : checkC.settle,
                    curve: checkC.clamped,
                    builder: (BuildContext context, double k, Widget? _) =>
                        body(k),
                  )
                : body(0),
          ),
    );

    if (tappable) {
      chip = GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: () {
          if (!sel) AppHaptics.tick();
          onTap!();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: IconSpec.tapTarget),
          child: Center(widthFactor: 1, child: chip),
        ),
      );
    }

    return Semantics(
      button: tappable,
      selected: sel,
      label: label,
      onTap: tappable
          ? () {
              if (!sel) AppHaptics.tick();
              onTap!();
            }
          : null,
      excludeSemantics: tappable,
      child: chip,
    );
  }
}

OutlinedBorder _chipShape(double t, Color outline, bool selected) {
  final StadiumBorder pill = StadiumBorder(side: BorderSide(color: outline));
  final RoundedRectangleBorder squircle = RoundedRectangleBorder(
    borderRadius: Radii.squircleR,
    side: BorderSide(color: selected ? outline.withValues(alpha: 0) : outline),
  );
  if (t <= 0) return pill;
  if (t >= 1) return squircle;
  return ShapeBorder.lerp(pill, squircle, t)! as OutlinedBorder;
}

/// Single-choice button group matching Kuber (`KuberButtonGroup`).
///
/// Selected option renders as a `12dp` `primary` / `onPrimary` squircle;
/// unselected options render as pills on `surfaceContainerHigh`. At Expressive,
/// pressing an option widens it by 15% and squeezes neighbors on `springFast`.
class SegmentedToggle<T> extends StatefulWidget {
  const SegmentedToggle({
    required this.options,
    required this.selected,
    required this.onChanged,
    this.badges = const <Object?, String>{},
    this.counts = const <Object?, int>{},
    this.compact = false,
    this.showCheck = false,
    super.key,
  });

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final Map<Object?, String> badges;
  final Map<Object?, int> counts;
  final bool compact;
  final bool showCheck;

  @override
  State<SegmentedToggle<T>> createState() => _SegmentedToggleState<T>();
}

class _SegmentedToggleState<T> extends State<SegmentedToggle<T>>
    with SingleTickerProviderStateMixin {
  static const double _gap = Space.sm;
  final ValueNotifier<double> _v = ValueNotifier<double>(0);
  AnimationController? _c;
  int _pressed = -1;
  bool _down = false;
  Offset? _downAt;

  AnimationController get _ctrl =>
      _c ??= (AnimationController.unbounded(vsync: this)
        ..addListener(() => _v.value = _c!.value));

  @override
  void dispose() {
    _c?.dispose();
    _v.dispose();
    super.dispose();
  }

  void _press(int i, PointerDownEvent e) {
    setState(() {
      _pressed = i;
      _down = true;
    });
    _downAt = e.position;
    if (Motion.levelOf(context) == MotionLevel.expressive) {
      _ctrl.springTo(1, Motion.springFast);
    }
  }

  void _release([PointerEvent? _]) {
    if (!_down) return;
    setState(() => _down = false);
    _downAt = null;
    if (Motion.levelOf(context) == MotionLevel.expressive) {
      _ctrl.springTo(0, Motion.springDefault);
    }
  }

  void _select(T value) {
    if (value == widget.selected) return;
    AppHaptics.tick();
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final MotionLevel level = Motion.levelOf(context);
    final bool expressive = level == MotionLevel.expressive;
    final int n = widget.options.length;
    final double height = widget.compact ? 34 : 40;
    final Curve checkCurve = Motion.spatialCurve(
      level,
      Motion.standardCurve,
    ).clamped;
    final Duration checkTime = level == MotionLevel.off
        ? Duration.zero
        : Motion.spatialCurve(level, Motion.standardCurve).settle;

    Widget item(int i, double flex) {
      final (T value, String label) = widget.options[i];
      final bool sel = value == widget.selected;
      final bool pressed = _down && _pressed == i;
      final Color fg = sel ? c.onPrimary : c.onSurface;
      final String? badge =
          widget.badges[value] ?? widget.counts[value]?.toString();

      return Flexible(
        flex: (flex * 1000).round().clamp(1, 1 << 30),
        fit: FlexFit.tight,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (PointerDownEvent e) => _press(i, e),
          onPointerMove: (PointerMoveEvent e) {
            final Offset? d = _downAt;
            if (d != null && (e.position - d).distance > kTouchSlop) _release();
          },
          onPointerUp: _release,
          onPointerCancel: _release,
          child: Semantics(
            button: true,
            selected: sel,
            inMutuallyExclusiveGroup: true,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: sel ? 1 : 0),
              duration: _selectDuration(level),
              curve: Motion.curveEffects,
              builder: (BuildContext context, double t, Widget? _) =>
                  AnimatedBuilder(
                    animation: _v,
                    builder: (BuildContext context, Widget? _) {
                      final double rest = expressive
                          ? height / 2 +
                                (kSelectedChipRadius - height / 2) * t
                          : (sel ? kSelectedChipRadius : height / 2);
                      final double pr = expressive && _pressed == i
                          ? _v.value
                          : 0;
                      final double r = (rest + (8 - rest) * pr).clamp(
                        0.0,
                        999.0,
                      );
                      final BorderRadius br = BorderRadius.circular(r);
                      return Material(
                        color: Color.lerp(c.surfaceContainerHigh, c.primary, t),
                        animationDuration: Duration.zero,
                        shape: RoundedRectangleBorder(borderRadius: br),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          enableFeedback: false,
                          splashFactory: NoSplash.splashFactory,
                          overlayColor: pressedLayer(c),
                          onTap: () => _select(value),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: height),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Space.md,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  if (widget.showCheck && n < 4)
                                    TweenAnimationBuilder<double>(
                                      tween: Tween<double>(end: sel ? 1 : 0),
                                      duration: checkTime,
                                      curve: checkCurve,
                                      builder:
                                          (
                                            BuildContext context,
                                            double k,
                                            Widget? child,
                                          ) => ClipRect(
                                            child: Align(
                                              alignment: Alignment.centerLeft,
                                              widthFactor: k.clamp(0.0, 1.0),
                                              child: Opacity(
                                                opacity: k.clamp(0.0, 1.0),
                                                child: child,
                                              ),
                                            ),
                                          ),
                                      child: Padding(
                                        padding: const EdgeInsets.only(right: 6),
                                        child: Icon(
                                          Icons.check_rounded,
                                          size: 18,
                                          color: fg,
                                        ),
                                      ),
                                    ),
                                  Flexible(
                                    child: AnimatedWeight(
                                      label,
                                      isActive: sel || pressed,
                                      rest: 600,
                                      active: 700,
                                      textAlign: TextAlign.center,
                                      style: AppType.titleSmall.copyWith(
                                        color: fg,
                                      ),
                                    ),
                                  ),
                                  if (badge != null) ...<Widget>[
                                    const SizedBox(width: 6),
                                    Text(
                                      badge,
                                      style: AppType.monoLabel.copyWith(
                                        color: sel
                                            ? c.onPrimary.withValues(alpha: 0.85)
                                            : c.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
            ),
          ),
        ),
      );
    }

    return IntrinsicHeight(
      child: AnimatedBuilder(
        animation: _v,
        builder: (BuildContext context, Widget? _) {
          final double grow = expressive && _pressed >= 0 && n > 1
              ? 1 + Motion.buttonGroupWiden * _v.value
              : 1.0;
          final double other = n > 1 ? (n - grow) / (n - 1) : 1.0;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int i = 0; i < n; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: _gap),
                item(i, i == _pressed ? grow : other),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Environment icon badge.
class EnvTile extends StatelessWidget {
  const EnvTile({
    required this.icon,
    required this.colourIndex,
    this.size = 28,
    this.radius = Radii.full,
    super.key,
  });

  const EnvTile.none({this.size = 28, this.radius = Radii.full, super.key})
    : icon = Icons.public_off_rounded,
      colourIndex = null;

  final IconData icon;
  final int? colourIndex;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final Color fg = colourIndex == null
        ? c.iconMuted
        : c.cat(colourIndex!);
    final Color bg = colourIndex == null
        ? c.surfaceContainerHigh
        : c.catContainer(colourIndex!);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, size: size * 0.64, color: fg),
    );
  }
}
