import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../motion/motion.dart';
import '../theme/app_theme.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_icon_button.dart';

/// Geometry of the morphing floating header (matches Kuber / Mull).
abstract final class HeaderSpec {
  static const double padTop = 14;
  static const double padBottom = Space.md;
  static const double row = 48;

  static const double margin = HeaderThresholds.pillMargin;
  static const double top = HeaderThresholds.pillTop;
  static const double pillHeight = HeaderThresholds.pillHeight;
  static const double radius = HeaderThresholds.pillRadius;

  static const double hideDistance = 72;
  static const double titleScale = 16 / 22;
  static const double minTitle = 96;
  static const double noButtonShift = 8;
  static const double subtitleFadeEnd = 0.4;
  static const double titleDropEnd = 0.6;
}

/// Fixed header setting override for animated preview cards in `FloatingHeaderSheet`.
class HeaderPreview {
  const HeaderPreview({required this.mode});

  final FloatingHeaderMode mode;
}

/// Morphing header used by tab roots and pushed pages inside a [HeaderPage].
class AppHeader extends StatelessWidget {
  const AppHeader({
    required this.title,
    this.onBack,
    this.actions = const <Widget>[],
    this.backLabel = 'Back',
    this.collapsed = false,
    this.subtitle,
    this.pillTitle,
    this.leading,
    super.key,
  });

  static int debugBuildCount = 0;

  final String title;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final String backLabel;
  final bool collapsed;
  final String? subtitle;
  final String? pillTitle;
  final Widget? leading;

  (double, double) _lines(BuildContext context) {
    double h(String text, TextStyle style) {
      final TextPainter tp = TextPainter(
        text: TextSpan(text: text, style: style),
        maxLines: 1,
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
      )..layout();
      final double v = tp.height;
      tp.dispose();
      return v;
    }

    return (
      h('Ag', AppType.headerTitle),
      subtitle == null ? 0.0 : h('Ag', AppType.monoLabel),
    );
  }

  double restHeight(BuildContext context) {
    final (double t, double s) = _lines(context);
    return HeaderSpec.padTop +
        math.max(HeaderSpec.row, t + s) +
        HeaderSpec.padBottom;
  }

  @override
  Widget build(BuildContext context) {
    debugBuildCount++;
    final _HeaderScope? scope = _HeaderScope.maybeOf(context);
    if (scope == null) return _legacy(context);

    final AppColors c = context.colors;
    final Widget? lead =
        leading ??
        (onBack == null
            ? null
            : AppIconButton(
                icon: Icons.arrow_back_rounded,
                onPressed: onBack,
                semanticLabel: backLabel,
              ));
    final bool hasBack = lead != null;
    final (double, double) lines = _lines(context);
    final Widget content = SizedBox(
      height: scope.restHeight,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          hasBack ? Space.lg : Space.screen,
          HeaderSpec.padTop,
          actions.isEmpty ? Space.screen : Space.lg,
          HeaderSpec.padBottom,
        ),
        child: Row(
          children: <Widget>[
            if (hasBack) ...<Widget>[
              lead,
              const SizedBox(width: 6),
            ],
            Expanded(
              child: _TitleSlot(
                title: title,
                pillTitle: pillTitle,
                subtitle: subtitle,
                titleHeight: lines.$1,
                subtitleHeight: lines.$2,
                progress: scope.floating
                    ? scope.progress
                    : kAlwaysDismissedAnimation,
                pilled: scope.pilled,
                leadShift: hasBack ? 0 : HeaderSpec.noButtonShift,
                trailShift: actions.isEmpty ? HeaderSpec.noButtonShift : 0,
                dropBelow: MediaQuery.textScalerOf(context).scale(1) >= 1.5
                    ? double.infinity
                    : HeaderSpec.minTitle,
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );

    if (scope.floating) {
      return _FloatingSurface(scope: scope, child: content);
    }
    return ColoredBox(
      color: c.surface,
      child: Padding(
        padding: EdgeInsets.only(top: scope.statusBar),
        child: content,
      ),
    );
  }

  Widget _legacy(BuildContext context) {
    final AppColors c = context.colors;
    final Widget? lead =
        leading ??
        (onBack == null
            ? null
            : AppIconButton(
                icon: Icons.arrow_back_rounded,
                onPressed: onBack,
                semanticLabel: backLabel,
              ));
    final bool hasBack = lead != null;
    return AnimatedContainer(
      duration: Motion.of(context, Motion.fast),
      decoration: BoxDecoration(
        color: collapsed ? c.surface : c.surface.withValues(alpha: 0),
        border: Border(
          bottom: BorderSide(
            color: collapsed ? c.divider : c.divider.withValues(alpha: 0),
          ),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          hasBack ? Space.lg : Space.screen,
          collapsed ? Space.sm : HeaderSpec.padTop,
          actions.isEmpty ? Space.screen : Space.lg,
          collapsed ? Space.sm : HeaderSpec.padBottom,
        ),
        child: Row(
          children: <Widget>[
            if (hasBack) ...<Widget>[
              lead,
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  AnimatedDefaultTextStyle(
                    duration: Motion.of(context, Motion.fast),
                    style:
                        (collapsed ? AppType.screenTitle : AppType.headerTitle)
                            .copyWith(color: c.onSurface),
                    child: Text(
                      collapsed ? (pillTitle ?? title) : title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: AppType.monoLabel.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }
}

class _HeaderScope extends InheritedWidget {
  const _HeaderScope({
    required this.hide,
    required this.hidden,
    required this.pins,
    required this.progress,
    required this.restAlpha,
    required this.pillAlpha,
    required this.contentAlpha,
    required this.pilled,
    required this.scrollPx,
    required this.level,
    required this.floating,
    required this.statusBar,
    required this.restHeight,
    required super.child,
  });

  final Animation<double> hide;
  final ValueListenable<bool> hidden;
  final bool pins;
  final Animation<double> progress;
  final Animation<double> restAlpha;
  final Animation<double> pillAlpha;
  final Animation<double> contentAlpha;
  final ValueListenable<bool> pilled;
  final ValueListenable<double> scrollPx;
  final MotionLevel level;
  final bool floating;
  final double statusBar;
  final double restHeight;

  static _HeaderScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_HeaderScope>();

  @override
  bool updateShouldNotify(_HeaderScope oldWidget) =>
      level != oldWidget.level ||
      floating != oldWidget.floating ||
      pins != oldWidget.pins ||
      statusBar != oldWidget.statusBar ||
      restHeight != oldWidget.restHeight ||
      scrollPx != oldWidget.scrollPx;
}

/// Coordinates a morphing [AppHeader] with its scrollable [body] using a single
/// vertical [NotificationListener].
class HeaderPage extends ConsumerStatefulWidget {
  const HeaderPage({
    required this.header,
    required this.body,
    this.floating = true,
    this.scrollAway = false,
    this.preview,
    super.key,
  });

  final AppHeader header;
  final Widget body;
  final bool floating;
  final bool scrollAway;
  final HeaderPreview? preview;

  static double insetOf(BuildContext context) {
    final _HeaderScope? s =
        context.getInheritedWidgetOfExactType<_HeaderScope>();
    return s == null ? 0 : s.statusBar + s.restHeight;
  }

  static Widget gap() =>
      Builder(builder: (BuildContext c) => SizedBox(height: insetOf(c)));

  static Widget sliverGap() => Builder(
    builder: (BuildContext c) =>
        SliverToBoxAdapter(child: SizedBox(height: insetOf(c))),
  );

  /// Top sliver spacer right above a [HeaderSearchBar] so the search bar starts
  /// directly below the rest header without duplicating status-bar height.
  static Widget searchGap() => Builder(
    builder: (BuildContext c) {
      final _HeaderScope? s = _HeaderScope.maybeOf(c);
      final double h = s == null
          ? 0
          : math.max(0.0, s.restHeight - HeaderSpec.top);
      return SliverToBoxAdapter(child: SizedBox(height: h));
    },
  );

  @override
  ConsumerState<HeaderPage> createState() => _HeaderPageState();
}

class _HeaderPageState extends ConsumerState<HeaderPage>
    with TickerProviderStateMixin {
  late final AnimationController _p = AnimationController.unbounded(
    vsync: this,
  );
  late final AnimationController _a0 = AnimationController(
    vsync: this,
    value: 1,
  );
  late final AnimationController _a1 = AnimationController(vsync: this);
  late final AnimationController _shift = AnimationController.unbounded(
    vsync: this,
  );
  late final AnimationController _h = AnimationController.unbounded(
    vsync: this,
  );
  late final AnimationController _scrim = AnimationController(vsync: this);
  final ProxyAnimation _contentAlpha = ProxyAnimation(kAlwaysCompleteAnimation);

  final ValueNotifier<double> _away = ValueNotifier<double>(0);
  final ValueNotifier<bool> _hiddenN = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _pillN = ValueNotifier<bool>(false);
  final ValueNotifier<double> _scrollPx = ValueNotifier<double>(0);

  bool _pill = false;
  bool _scrolled = false;
  double _pixels = 0;
  double _down = 0;
  double _up = 0;
  double _moved = 0;
  Timer? _showTimer;
  MotionLevel _level = MotionLevel.expressive;
  bool _on = true;
  bool _setting = true;
  FloatingHeaderMode _mode = FloatingHeaderMode.always;
  double _headerExtent = 0;
  double _statusBar = 0;
  double _restHeight = HeaderSpec.padTop + HeaderSpec.row + HeaderSpec.padBottom;

  bool get _floats => _on && widget.floating;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync(mode: widget.preview?.mode ?? ref.read(floatingHeaderProvider));
  }

  @override
  void didUpdateWidget(HeaderPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.floating != widget.floating ||
        oldWidget.scrollAway != widget.scrollAway ||
        oldWidget.preview?.mode != widget.preview?.mode) {
      _sync(mode: widget.preview?.mode ?? ref.read(floatingHeaderProvider));
    }
  }

  void _sync({required FloatingHeaderMode mode}) {
    final bool setting = mode != FloatingHeaderMode.off;
    _setting = setting;
    final bool on = !widget.scrollAway && setting;
    final MotionLevel level = Motion.levelOf(context);
    final double sb = MediaQuery.paddingOf(context).top;
    final double restH = widget.header.restHeight(context);
    final double extent = sb + restH;
    final bool first = _headerExtent == 0;
    if (first ||
        on != _on ||
        mode != _mode ||
        level != _level ||
        extent != _headerExtent ||
        sb != _statusBar ||
        restH != _restHeight) {
      _on = on;
      _mode = mode;
      _level = level;
      _headerExtent = extent;
      _statusBar = sb;
      _restHeight = restH;
      _snap();
    }
  }

  @override
  void dispose() {
    _showTimer?.cancel();
    for (final AnimationController c in <AnimationController>[
      _p,
      _a0,
      _a1,
      _shift,
      _h,
      _scrim,
    ]) {
      c.dispose();
    }
    _away.dispose();
    _hiddenN.dispose();
    _pillN.dispose();
    _scrollPx.dispose();
    super.dispose();
  }

  void _setPill(bool pill) {
    if (pill == _pill) return;
    _pill = pill;
    _pillN.value = pill;
    final double t = pill ? 1.0 : 0.0;
    switch (_level) {
      case MotionLevel.expressive:
        unawaited(
          _p
              .springTo(t, pill ? Motion.springDefault : Motion.springStandard)
              .orCancel
              .catchError((_) {}),
        );
      case MotionLevel.subtle:
        _p.value = t;
        _a0.animateTo(
          1 - t,
          duration: pill ? Motion.fxInstant : Motion.fxFast,
          curve: Motion.curveEffects,
        );
        _a1.animateTo(
          t,
          duration: pill ? Motion.fxFast : Motion.fxInstant,
          curve: Motion.curveEffects,
        );
        _contentAlpha.parent = pill ? _a1 : _a0;
        if (pill) {
          _shift.value = 4;
          unawaited(
            _shift
                .springTo(0, Motion.springSubtle)
                .orCancel
                .catchError((_) {}),
          );
        } else {
          _shift.value = 0;
        }
        _scrim.animateTo(
          t,
          duration: pill ? Motion.fxDefault : Motion.fxFast,
          curve: Motion.curveEffects,
        );
      case MotionLevel.off:
        _p.value = t;
        _scrim.value = t;
    }
  }

  void _setHidden(bool hidden) {
    if (hidden == _hiddenN.value) return;
    _hiddenN.value = hidden;
    final double t = hidden ? 1.0 : 0.0;
    switch (_level) {
      case MotionLevel.expressive:
        unawaited(
          _h
              .springTo(
                t,
                hidden ? Motion.springStandard : Motion.springDefault,
              )
              .orCancel
              .catchError((_) {}),
        );
      case MotionLevel.subtle:
        _h.animateTo(
          t,
          duration: Motion.fxFast,
          curve: Motion.curveEffects,
        );
      case MotionLevel.off:
        _h.animateTo(t, duration: Motion.fxInstant);
    }
  }

  void _setScrolled(bool scrolled) {
    if (scrolled == _scrolled) return;
    _scrolled = scrolled;
    if (_level == MotionLevel.off) {
      _scrim.value = scrolled ? 1 : 0;
    } else {
      _scrim.animateTo(
        scrolled ? 1 : 0,
        duration: Motion.fxDefault,
        curve: Motion.curveEffects,
      );
    }
  }

  void _snap() {
    _showTimer?.cancel();
    _down = _up = _moved = 0;
    _pill = _floats && _pixels >= HeaderThresholds.pillOn;
    _pillN.value = _pill;
    final double t = _pill ? 1.0 : 0.0;
    _p.value = t;
    _a0.value = 1 - t;
    _a1.value = t;
    _shift.value = 0;
    _contentAlpha.parent = _level == MotionLevel.subtle
        ? (_pill ? _a1 : _a0)
        : kAlwaysCompleteAnimation;
    _hiddenN.value = false;
    _h.value = 0;
    _scrolled = _pixels > 0;
    final bool carried = !_on && widget.floating;
    _scrim.value = !_on ? (_scrolled ? 1 : 0) : t;
    _away.value = carried ? _pixels.clamp(0, _headerExtent) : 0;
  }

  bool _keyboardOpen() => View.of(context).viewInsets.bottom > 0;

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical || n.depth != 0) return false;
    final double px = n.metrics.pixels - n.metrics.minScrollExtent;
    _pixels = px;
    if (_scrollPx.value != px) _scrollPx.value = px;
    if (!_on && widget.floating) {
      final double a = px.clamp(0.0, _headerExtent);
      if (a != _away.value) _away.value = a;
      _setScrolled(px > 0);
      if (widget.scrollAway && _setting) {
        if (px > _headerExtent + HeaderThresholds.pillOff) {
          _hideByMode(n);
        } else {
          _setHidden(false);
          _showTimer?.cancel();
          _down = _up = _moved = 0;
        }
      }
      return false;
    }
    if (!_floats) return false;
    if (!_pill && px >= HeaderThresholds.pillOn) {
      _setPill(true);
    } else if (_pill && px <= HeaderThresholds.pillOff) {
      _setPill(false);
      _setHidden(false);
      _showTimer?.cancel();
      _down = _up = _moved = 0;
    }
    if (_pill) _hideByMode(n);
    return false;
  }

  void _hideByMode(ScrollNotification n) {
    final double delta = n is ScrollUpdateNotification
        ? (n.scrollDelta ?? 0)
        : 0.0;
    switch (_mode) {
      case FloatingHeaderMode.scrollUp:
        if (delta > 0) {
          _down += delta;
          _up = 0;
          if (_down > HeaderThresholds.hideAfter && !_keyboardOpen()) {
            _setHidden(true);
          }
        } else if (delta < 0) {
          _up -= delta;
          _down = 0;
          if (_up > HeaderThresholds.showAfter) _setHidden(false);
        }
      case FloatingHeaderMode.scrollStop:
        if (delta != 0) {
          _showTimer?.cancel();
          _moved += delta.abs();
          if (_moved > HeaderThresholds.hideAfter && !_keyboardOpen()) {
            _setHidden(true);
          }
        } else if (n is ScrollEndNotification) {
          _moved = 0;
          _showTimer?.cancel();
          _showTimer = Timer(HeaderThresholds.stopDelay, () {
            if (mounted) _setHidden(false);
          });
        }
      case FloatingHeaderMode.always:
      case FloatingHeaderMode.off:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.preview == null) {
      ref.listen<FloatingHeaderMode>(
        floatingHeaderProvider,
        (FloatingHeaderMode? _, FloatingHeaderMode next) => _sync(mode: next),
      );
    }
    final FloatingHeaderMode mode =
        widget.preview?.mode ?? ref.watch(floatingHeaderProvider);
    final bool setting = mode != FloatingHeaderMode.off;
    final bool on = !widget.scrollAway && setting;
    final MotionLevel level = Motion.levelOf(context);
    final double sb = _statusBar;
    final double restH = _restHeight;
    final bool scrollsAway = !on && widget.floating;

    final Widget scrim = Positioned(
      key: const ValueKey<String>('header-scrim'),
      top: 0,
      left: 0,
      right: 0,
      height: sb + 16,
      child: IgnorePointer(
        child: FadeTransition(
          opacity: on && level == MotionLevel.expressive
              ? _ClampedAnimation(_p)
              : _scrim,
          child: HeaderScrim(statusBar: sb),
        ),
      ),
    );

    Widget header = SizedBox(height: sb + restH, child: widget.header);
    header = ValueListenableBuilder<bool>(
      valueListenable: _hiddenN,
      child: header,
      builder: (BuildContext _, bool hidden, Widget? child) => IgnorePointer(
        ignoring: hidden,
        child: ExcludeSemantics(excluding: hidden, child: child),
      ),
    );
    header = _HideTransform(
      hide: _h,
      shift: _shift,
      away: scrollsAway ? _away : null,
      awayMax: sb + restH,
      level: level,
      child: header,
    );

    return _HeaderScope(
      hide: _h,
      hidden: _hiddenN,
      pins: setting,
      progress: _p,
      restAlpha: _a0,
      pillAlpha: _a1,
      contentAlpha: _contentAlpha,
      pilled: _pillN,
      scrollPx: _scrollPx,
      level: level,
      floating: _floats,
      statusBar: sb,
      restHeight: restH,
      child: Stack(
        children: <Widget>[
          NotificationListener<ScrollNotification>(
            key: const ValueKey<String>('header-body'),
            onNotification: _onScroll,
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: widget.body,
            ),
          ),
          if (_floats) scrim,
          Positioned(
            key: const ValueKey<String>('header-top'),
            top: 0,
            left: 0,
            right: 0,
            child: RepaintBoundary(
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                child: header,
              ),
            ),
          ),
          if (!_floats && scrollsAway) scrim,
        ],
      ),
    );
  }
}

class _HideTransform extends StatelessWidget {
  const _HideTransform({
    required this.hide,
    required this.shift,
    required this.away,
    required this.awayMax,
    required this.level,
    required this.child,
  });

  final Animation<double> hide;
  final Animation<double> shift;
  final ValueListenable<double>? away;
  final double awayMax;
  final MotionLevel level;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ValueListenable<double>? a = away;
    if (a != null) {
      return ValueListenableBuilder<double>(
        valueListenable: a,
        child: child,
        builder: (BuildContext _, double v, Widget? c) => Transform.translate(
          offset: Offset(0, -math.min(v, awayMax)),
          child: c,
        ),
      );
    }
    final double dist = switch (level) {
      MotionLevel.expressive => HeaderSpec.hideDistance,
      MotionLevel.subtle => 4.0,
      MotionLevel.off => 0.0,
    };
    final double fade = level == MotionLevel.expressive ? 1.25 : 1.0;
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[hide, shift]),
      child: child,
      builder: (BuildContext _, Widget? c) {
        final double h = hide.value;
        final double o = (1 - h * fade).clamp(0.0, 1.0);
        return Transform.translate(
          offset: Offset(0, shift.value - h * dist),
          child: Opacity(opacity: o, alwaysIncludeSemantics: true, child: c),
        );
      },
    );
  }
}

class _SurfacePainter extends CustomPainter {
  _SurfacePainter({
    required this.progress,
    required this.restAlpha,
    required this.pillAlpha,
    required this.subtle,
    required this.restBottom,
    required this.pillTop,
    required this.pillBottom,
    required this.rest,
    required this.pill,
    required this.border,
  }) : super(
         repaint: Listenable.merge(<Listenable>[progress, restAlpha, pillAlpha]),
       );

  final Animation<double> progress;
  final Animation<double> restAlpha;
  final Animation<double> pillAlpha;
  final bool subtle;
  final double restBottom;
  final double pillTop;
  final double pillBottom;
  final Color rest;
  final Color pill;
  final Color border;

  RRect rrectAt(Size size, double p) {
    final double pp = math.max(0.0, p);
    final double cq = p.clamp(0.0, 1.0);
    final double m = HeaderSpec.margin * pp;
    final double top = pillTop * pp;
    final double bottom = restBottom + (pillBottom - restBottom) * p;
    return RRect.fromLTRBR(
      m,
      top,
      size.width - m,
      math.max(top, bottom),
      Radius.circular(HeaderSpec.radius * cq),
    );
  }

  void _paintAt(Canvas canvas, Size size, double p, double alpha) {
    if (alpha <= 0) return;
    final double cq = p.clamp(0.0, 1.0);
    final RRect r = rrectAt(size, p);
    final double a = cq * alpha;
    final Color fill = Color.lerp(rest, pill, cq)!;
    canvas.drawRRect(
      r,
      Paint()..color = fill.withValues(alpha: fill.a * alpha),
    );
    if (a > 0) {
      canvas.drawRRect(
        r.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = border.withValues(alpha: border.a * a),
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    _lastSize = size;
    if (subtle) {
      _paintAt(canvas, size, 0, restAlpha.value);
      _paintAt(canvas, size, 1, pillAlpha.value);
    } else {
      _paintAt(canvas, size, progress.value, 1);
    }
  }

  Size _lastSize = Size.zero;

  @override
  bool? hitTest(Offset position) =>
      rrectAt(_lastSize, subtle ? 0 : progress.value).contains(position);

  @override
  bool shouldRepaint(_SurfacePainter oldWidget) =>
      oldWidget.rest != rest ||
      oldWidget.pill != pill ||
      oldWidget.border != border ||
      oldWidget.subtle != subtle ||
      oldWidget.restBottom != restBottom ||
      oldWidget.pillTop != pillTop ||
      oldWidget.pillBottom != pillBottom ||
      oldWidget.progress != progress;
}

class _FloatingSurface extends StatelessWidget {
  const _FloatingSurface({required this.scope, required this.child});

  final _HeaderScope scope;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final double sb = scope.statusBar;
    return CustomPaint(
      painter: _SurfacePainter(
        progress: scope.progress,
        restAlpha: scope.restAlpha,
        pillAlpha: scope.pillAlpha,
        subtle: scope.level == MotionLevel.subtle,
        restBottom: sb + scope.restHeight,
        pillTop: sb + HeaderSpec.top,
        pillBottom: sb + HeaderSpec.top + HeaderSpec.pillHeight,
        rest: c.surface,
        pill: c.surfaceContainer,
        border: c.outline,
      ),
      child: Padding(
        padding: EdgeInsets.only(top: sb),
        child: FadeTransition(
          opacity: scope.contentAlpha,
          child: AnimatedBuilder(
            animation: scope.progress,
            child: child,
            builder: (BuildContext _, Widget? ch) => Transform.translate(
              offset: Offset(0, -2 * scope.progress.value.clamp(0.0, 1.0)),
              child: ch,
            ),
          ),
        ),
      ),
    );
  }
}

class _TitleSlot extends StatelessWidget {
  const _TitleSlot({
    required this.title,
    required this.pillTitle,
    required this.subtitle,
    required this.titleHeight,
    required this.subtitleHeight,
    required this.progress,
    required this.pilled,
    required this.leadShift,
    required this.trailShift,
    required this.dropBelow,
  });

  final String title;
  final String? pillTitle;
  final String? subtitle;
  final double titleHeight;
  final double subtitleHeight;
  final Animation<double> progress;
  final ValueListenable<bool> pilled;
  final double leadShift;
  final double trailShift;
  final double dropBelow;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final TextStyle style = AppType.headerTitle.copyWith(color: c.onSurface);
    Text text(String s) =>
        Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    final String? swap = pillTitle;

    return LayoutBuilder(
      builder: (BuildContext _, BoxConstraints box) => AnimatedBuilder(
        animation: progress,
        builder: (BuildContext _, Widget? _) {
          final double cq = progress.value.clamp(0.0, 1.0);
          final double s = 1 - (1 - HeaderSpec.titleScale) * cq;
          final double lead = leadShift * cq;
          final double visual = math.max(
            0.0,
            box.maxWidth - lead - trailShift * cq,
          );
          final bool drop = visual < dropBelow;

          Widget titleLayer = swap == null
              ? text(title)
              : Stack(
                  children: <Widget>[
                    Opacity(
                      opacity: (1 - cq / 0.5).clamp(0.0, 1.0),
                      child: text(title),
                    ),
                    Opacity(
                      opacity: ((cq - 0.5) / 0.5).clamp(0.0, 1.0),
                      child: text(swap),
                    ),
                  ],
                );
          if (swap != null) {
            titleLayer = ExcludeSemantics(child: titleLayer);
            titleLayer = ValueListenableBuilder<bool>(
              valueListenable: pilled,
              child: titleLayer,
              builder: (BuildContext _, bool p, Widget? ch) => Semantics(
                header: true,
                label: p ? swap : title,
                child: ch,
              ),
            );
          }
          titleLayer = SizedBox(
            height: titleHeight,
            child: OverflowBox(
              alignment: AlignmentDirectional.centerStart,
              minWidth: 0,
              maxWidth: visual / s,
              child: titleLayer,
            ),
          );
          titleLayer = Transform(
            alignment: AlignmentDirectional.centerStart,
            transform: Matrix4.translationValues(
              lead,
              subtitleHeight / 2 * cq,
              0,
            )..scaleByDouble(s, s, 1, 1),
            child: titleLayer,
          );
          titleLayer = Opacity(
            opacity: drop
                ? (1 - cq / HeaderSpec.titleDropEnd).clamp(0.0, 1.0)
                : 1,
            alwaysIncludeSemantics: true,
            child: titleLayer,
          );

          return Align(
            alignment: AlignmentDirectional.centerStart,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                titleLayer,
                if (subtitle != null)
                  Opacity(
                    opacity: (1 - cq / HeaderSpec.subtitleFadeEnd).clamp(
                      0.0,
                      1.0,
                    ),
                    alwaysIncludeSemantics: true,
                    child: Text(
                      subtitle!,
                      style: AppType.monoLabel.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Sticky search bar that morphs from a rest bar (`48dp`) into a floating
/// `56dp` pill once it reaches the status bar inside `HeaderPage(scrollAway: true)`.
class HeaderSearchBar extends StatelessWidget {
  const HeaderSearchBar({required this.child, super.key});

  final Widget child;
  static const double restHeight = 48;

  @override
  Widget build(BuildContext context) {
    final _HeaderScope scope = _HeaderScope.maybeOf(context)!;
    return SliverPersistentHeader(
      pinned: scope.pins,
      delegate: _SearchBarDelegate(
        extent: scope.statusBar + HeaderSpec.top + restHeight + Space.md,
        pins: scope.pins,
        child: child,
      ),
    );
  }
}

class _SearchBarDelegate extends SliverPersistentHeaderDelegate {
  const _SearchBarDelegate({
    required this.extent,
    required this.pins,
    required this.child,
  });

  final double extent;
  final bool pins;
  final Widget child;

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => _SearchPill(under: pins ? shrinkOffset : 0, child: child);

  @override
  bool shouldRebuild(_SearchBarDelegate old) =>
      extent != old.extent || pins != old.pins || child != old.child;
}

class _SearchPill extends StatefulWidget {
  const _SearchPill({required this.under, required this.child});

  final double under;
  final Widget child;

  @override
  State<_SearchPill> createState() => _SearchPillState();
}

class _SearchPillState extends State<_SearchPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _p = AnimationController.unbounded(
    vsync: this,
  );
  bool _pill = false;
  _HeaderScope? _scope;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final _HeaderScope? next = _HeaderScope.maybeOf(context);
    if (_scope?.scrollPx != next?.scrollPx) {
      _scope?.scrollPx.removeListener(_updatePill);
      _scope = next;
      _scope?.scrollPx.addListener(_updatePill);
    } else {
      _scope = next;
    }
    _updatePill(animate: false);
  }

  @override
  void didUpdateWidget(_SearchPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updatePill();
  }

  void _updatePill({bool animate = true}) {
    final _HeaderScope? scope = _scope;
    final double scrollUnder = scope == null || !scope.pins
        ? 0.0
        : math.max(
            0.0,
            scope.scrollPx.value - math.max(0.0, scope.restHeight - HeaderSpec.top),
          );
    final double under = math.max(widget.under, scrollUnder);
    final bool pill = _pill
        ? under > HeaderThresholds.pillOff
        : under >= HeaderThresholds.pillOn;
    if (pill == _pill) return;
    _pill = pill;
    final double to = pill ? 1 : 0;
    if (!animate) {
      _p.value = to;
      return;
    }
    switch (Motion.levelOf(context)) {
      case MotionLevel.expressive:
        unawaited(
          _p
              .springTo(to, pill ? Motion.springDefault : Motion.springStandard)
              .orCancel
              .catchError((_) {}),
        );
      case MotionLevel.subtle:
        _p.animateTo(
          to,
          duration: Motion.fxFast,
          curve: Motion.curveEffects,
        );
      case MotionLevel.off:
        _p.value = to;
    }
  }

  @override
  void dispose() {
    _scope?.scrollPx.removeListener(_updatePill);
    _p.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final _HeaderScope scope = _HeaderScope.maybeOf(context)!;
    final double sb = scope.statusBar;
    final Widget bar = AnimatedBuilder(
      animation: _p,
      child: widget.child,
      builder: (BuildContext _, Widget? child) {
        final double p = _p.value;
        final double q = p.clamp(0.0, 1.0);
        final double side =
            Space.screen + (HeaderSpec.margin - Space.screen) * p;
        final double height =
            HeaderSearchBar.restHeight +
            (HeaderSpec.pillHeight - HeaderSearchBar.restHeight) * q;
        return Padding(
          padding: EdgeInsets.fromLTRB(side, sb + HeaderSpec.top, side, 0),
          child: Align(
            alignment: Alignment.topCenter,
            child: Container(
              height: height,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Color.lerp(c.surfaceContainerHigh, c.surfaceContainer, q),
                borderRadius: BorderRadius.circular(height / 2),
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(height / 2),
                border: Border.all(
                  color: c.outline.withValues(alpha: c.outline.a * q),
                ),
              ),
              child: child,
            ),
          ),
        );
      },
    );
    return Stack(
      children: <Widget>[
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: sb + 16,
          child: IgnorePointer(
            child: FadeTransition(
              opacity: _ClampedAnimation(_p),
              child: HeaderScrim(statusBar: sb),
            ),
          ),
        ),
        Positioned.fill(
          child: ValueListenableBuilder<bool>(
            valueListenable: scope.hidden,
            builder: (BuildContext _, bool hidden, Widget? child) =>
                IgnorePointer(
                  ignoring: hidden,
                  child: ExcludeSemantics(excluding: hidden, child: child),
                ),
            child: _HideTransform(
              hide: scope.hide,
              shift: kAlwaysDismissedAnimation,
              away: null,
              awayMax: 0,
              level: scope.level,
              child: bar,
            ),
          ),
        ),
      ],
    );
  }
}

/// Top gradient scrim beneath a floating header pill.
class HeaderScrim extends StatelessWidget {
  const HeaderScrim({required this.statusBar, super.key});

  final double statusBar;

  @override
  Widget build(BuildContext context) {
    final Color surface = context.colors.surface;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: <double>[0, statusBar * 0.5 / (statusBar + 16), 1],
          colors: <Color>[
            surface.withValues(alpha: 0.94),
            surface.withValues(alpha: 0.94),
            surface.withValues(alpha: 0),
          ],
        ),
      ),
    );
  }
}

class _ClampedAnimation extends Animation<double>
    with AnimationWithParentMixin<double> {
  _ClampedAnimation(this.parent);

  @override
  final Animation<double> parent;

  @override
  double get value => parent.value.clamp(0.0, 1.0);
}

/// Legacy helper kept during screen-by-screen migration; new screens use [HeaderPage].
class CollapseOnScroll extends StatefulWidget {
  const CollapseOnScroll({required this.builder, super.key});

  final Widget Function(BuildContext context, bool collapsed) builder;

  @override
  State<CollapseOnScroll> createState() => _CollapseOnScrollState();
}

class _CollapseOnScrollState extends State<CollapseOnScroll> {
  bool _collapsed = false;

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical || n.depth != 0) return false;
    final bool next = n.metrics.pixels > 24;
    if (next != _collapsed) setState(() => _collapsed = next);
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollNotification>(
    onNotification: _onScroll,
    child: widget.builder(context, _collapsed),
  );
}

/// The standard pushed page: morphing [HeaderPage] over a scrolling body,
/// with optional pinned strip [above] or bottom CTA [floating].
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    required this.title,
    required this.children,
    this.actions = const <Widget>[],
    this.subtitle,
    this.onBack,
    this.floating,
    this.bottomPadding = Space.bottomSafe,
    this.above,
    this.leading,
    super.key,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final List<Widget> actions;
  final VoidCallback? onBack;
  final Widget? floating;
  final double bottomPadding;
  final Widget? above;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final double bottom = MediaQuery.paddingOf(context).bottom;
    final bool kbOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final double listBottom = floating != null
        ? Space.xl
        : bottomPadding + bottom;
    final Widget body = above == null
        ? ListView(
            padding: EdgeInsets.fromLTRB(
              Space.screen,
              0,
              Space.screen,
              listBottom,
            ),
            children: <Widget>[
              HeaderPage.gap(),
              const SizedBox(height: Space.sm),
              ...children,
            ],
          )
        : ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, listBottom),
            children: <Widget>[
              HeaderPage.gap(),
              const SizedBox(height: Space.xs),
              above!,
              const SizedBox(height: Space.sm),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.screen),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ],
          );

    return Scaffold(
      backgroundColor: c.surface,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: Stack(
              children: <Widget>[
                HeaderPage(
                  header: AppHeader(
                    title: title,
                    subtitle: subtitle,
                    leading: leading,
                    onBack: onBack ?? () => Navigator.of(context).maybePop(),
                    actions: actions,
                  ),
                  body: body,
                ),
                if (floating != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 24,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: <Color>[
                              c.surface.withValues(alpha: 0),
                              c.surface,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (floating != null)
            ColoredBox(
              color: c.surface,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  Space.screen,
                  Space.sm,
                  Space.screen,
                  kbOpen ? Space.lg : bottom + Space.lg,
                ),
                child: floating,
              ),
            ),
        ],
      ),
    );
  }
}
