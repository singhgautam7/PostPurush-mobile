import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/http_method.dart';
import '../../core/motion/motion.dart';
import '../../core/routing/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_icon_button.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/chips.dart';
import '../../core/widgets/section_header.dart';
import '../about/app_mark.dart';
import '../settings/settings_controller.dart';

/// Kuber-aligned three-step welcome flow:
/// 1. Animated orbiting API showcase + local-first badge
/// 2. Key capabilities (Explore + QUERY, Configurable Home, Network & Speed, Dev tools)
/// 3. Make it yours: Light / Dark / System with circular ThemeRipple reveal
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final PageController _pages = PageController();
  int _step = 0;

  static const int _steps = 3;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    AppHaptics.confirm();
    await ref.read(settingsProvider.notifier).setOnboarded(value: true);
    if (mounted) context.go(Routes.home);
  }

  void _goTo(int page) {
    final int clamped = page.clamp(0, _steps - 1);
    setState(() => _step = clamped);
    final MotionLevel level = Motion.levelOf(context);
    if (level == MotionLevel.off) {
      _pages.jumpToPage(clamped);
    } else {
      unawaited(
        _pages.animateToPage(
          clamped,
          duration: const Duration(milliseconds: 360),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  void _next() {
    AppHaptics.tick();
    if (_step < _steps - 1) {
      _goTo(_step + 1);
    } else {
      _finish();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Scaffold(
      backgroundColor: c.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.screen),
              child: _TopRow(
                step: _step,
                steps: _steps,
                onSkip: _step == _steps - 1 ? null : _finish,
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (int i) {
                  if (i != _step) setState(() => _step = i);
                },
                children: const <Widget>[
                  _PromisePage(),
                  _FeaturesPage(),
                  _SetupThemePage(),
                ],
              ),
            ),
            _OnboardingNavBar(
              currentPage: _step,
              pageCount: _steps,
              showBack: _step > 0,
              onBack: () {
                AppHaptics.tick();
                _goTo(_step - 1);
              },
              primaryLabel: _step == _steps - 1 ? 'Get started' : 'Next',
              onPrimary: _next,
            ),
          ],
        ),
      ),
    );
  }
}

class _TopRow extends StatelessWidget {
  const _TopRow({required this.step, required this.steps, required this.onSkip});

  final int step;
  final int steps;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return SizedBox(
      height: IconSpec.tapTarget,
      child: Row(
        children: <Widget>[
          Text(
            '${step + 1} of $steps',
            style: AppType.monoLabel.copyWith(color: c.onSurfaceVariant),
          ),
          const Spacer(),
          if (onSkip != null)
            AppButton(
              label: 'Skip',
              compact: true,
              type: AppButtonType.text,
              onPressed: onSkip,
            ),
        ],
      ),
    );
  }
}

class _OnboardingEntrance extends StatefulWidget {
  const _OnboardingEntrance({
    required this.child,
    this.delay = Duration.zero,
  });

  final Widget child;
  final Duration delay;

  @override
  State<_OnboardingEntrance> createState() => _OnboardingEntranceState();
}

class _OnboardingEntranceState extends State<_OnboardingEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );
  late final Animation<double> _value = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );
  bool _reduced = false;
  bool _subtle = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final MotionLevel level = Motion.levelOf(context);
    _reduced = level == MotionLevel.off;
    _subtle = level == MotionLevel.subtle;
    if (_reduced) {
      _controller.duration = Motion.reducedFade;
    } else if (_subtle) {
      _controller.duration = Motion.fxDefault;
    }
    Future<void>.delayed(_reduced || _subtle ? Duration.zero : widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double k = _subtle ? 0.5 : 1.0;
    final double rise = _reduced ? 0.0 : 14.0 * k;
    return FadeTransition(
      opacity: _value,
      child: AnimatedBuilder(
        animation: _value,
        child: widget.child,
        builder: (BuildContext _, Widget? c) {
          final double t = _value.value;
          return Transform.translate(
            offset: Offset(0, rise * (1 - t)),
            child: c,
          );
        },
      ),
    );
  }
}

/// Scrollable onboarding wrapper that keeps large text scales safe and adds a
/// bottom gradient fade into [AppColors.surface].
class _ScrollableWithFade extends StatelessWidget {
  const _ScrollableWithFade({required this.child, this.center = false});

  final Widget child;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Stack(
      children: <Widget>[
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) =>
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  Space.screen,
                  Space.md,
                  Space.screen,
                  Space.xxl,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - Space.xxl - Space.md)
                        .clamp(0.0, double.infinity),
                  ),
                  child: Align(
                    alignment: center ? Alignment.center : Alignment.topLeft,
                    child: child,
                  ),
                ),
              ),
        ),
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
    );
  }
}

/// Page 1: Orbiting API hero visual + offline-first promise.
class _PromisePage extends StatelessWidget {
  const _PromisePage();

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return _ScrollableWithFade(
      center: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const _OrbitingApiShowcase(size: 224),
          const SizedBox(height: Space.lg),
          _OnboardingEntrance(
            delay: const Duration(milliseconds: 60),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.md,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                borderRadius: Radii.chipR,
                border: Border.all(color: c.outline),
                color: c.surfaceContainer,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: Space.sm,
                children: <Widget>[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: c.success,
                      shape: BoxShape.circle,
                    ),
                  ),
                  Text(
                    'LOCAL-FIRST · ON DEVICE',
                    style: AppType.monoLabelStrong.copyWith(
                      color: c.onSurfaceVariant,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.lg),
          _OnboardingEntrance(
            delay: const Duration(milliseconds: 140),
            child: Text(
              'Your requests.\nYour device.',
              textAlign: TextAlign.center,
              style: AppType.display.copyWith(color: c.onSurface),
            ),
          ),
          const SizedBox(height: Space.md),
          _OnboardingEntrance(
            delay: const Duration(milliseconds: 220),
            child: Text(
              'Compose, test, and inspect APIs without accounts, cloud sync, '
              'or telemetry.',
              textAlign: TextAlign.center,
              style: AppType.body.copyWith(color: c.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrbitingApiShowcase extends StatefulWidget {
  const _OrbitingApiShowcase({required this.size});

  final double size;

  @override
  State<_OrbitingApiShowcase> createState() => _OrbitingApiShowcaseState();
}

class _OrbitingApiShowcaseState extends State<_OrbitingApiShowcase>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  );
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = Motion.levelOf(context) == MotionLevel.off;
    if (_still) {
      _controller.stop();
      _controller.value = 0.12;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: widget.size,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (BuildContext _, Widget? mark) {
              final double t = _controller.value * math.pi * 2;
              final double orbitR = widget.size * 0.39;
              final Offset center = Offset(widget.size / 2, widget.size / 2);
              return Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  CustomPaint(
                    size: Size.square(widget.size),
                    painter: _OrbitRingPainter(
                      progress: _controller.value,
                      ringColor: c.onSurface.withValues(alpha: 0.12),
                      dashColor: c.primary.withValues(alpha: 0.3),
                      dotPrimary: c.primary,
                      dotAccent: c.accent,
                    ),
                  ),
                  _OrbitTag(
                    center: center,
                    radius: orbitR,
                    angle: t,
                    label: 'GET',
                    fill: c.successContainer,
                    fg: c.onSuccessContainer,
                    border: c.success.withValues(alpha: 0.3),
                  ),
                  _OrbitTag(
                    center: center,
                    radius: orbitR * 0.84,
                    angle: t + (math.pi * 2 / 3),
                    label: 'POST',
                    fill: c.primaryContainer,
                    fg: c.onPrimaryContainer,
                    border: c.primary.withValues(alpha: 0.3),
                  ),
                  _OrbitTag(
                    center: center,
                    radius: orbitR * 0.94,
                    angle: t + (math.pi * 4 / 3),
                    label: 'QUERY',
                    fill: c.surfaceContainerHigh,
                    fg: c.onSurface,
                    border: c.outline,
                  ),
                  Transform.scale(
                    scale: 1 + math.sin(t) * 0.025,
                    child: mark,
                  ),
                ],
              );
            },
            child: const AppMark.tile(size: 76),
          ),
        ),
      ),
    );
  }
}

class _OrbitTag extends StatelessWidget {
  const _OrbitTag({
    required this.center,
    required this.radius,
    required this.angle,
    required this.label,
    required this.fill,
    required this.fg,
    required this.border,
  });

  final Offset center;
  final double radius;
  final double angle;
  final String label;
  final Color fill;
  final Color fg;
  final Color border;

  @override
  Widget build(BuildContext context) {
    final double x = center.dx + math.cos(angle) * radius - 26;
    final double y = center.dy + math.sin(angle) * radius - 12;
    return Positioned(
      left: x,
      top: y,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: Radii.chipR,
          border: Border.all(color: border),
        ),
        child: Text(
          label,
          style: AppType.monoLabelStrong.copyWith(fontSize: 10.5, color: fg),
        ),
      ),
    );
  }
}

class _OrbitRingPainter extends CustomPainter {
  const _OrbitRingPainter({
    required this.progress,
    required this.ringColor,
    required this.dashColor,
    required this.dotPrimary,
    required this.dotAccent,
  });

  final double progress;
  final Color ringColor;
  final Color dashColor;
  final Color dotPrimary;
  final Color dotAccent;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double r = size.shortestSide * 0.39;
    final Paint ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = ringColor;
    canvas.drawCircle(center, r, ring);

    final Paint dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..color = dashColor;
    final double innerR = r * 0.68;
    const int segments = 18;
    const double arc = (math.pi * 2) / segments;
    for (int i = 0; i < segments; i++) {
      final double start = i * arc + progress * math.pi * 2 * 0.4;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: innerR),
        start,
        arc * 0.45,
        false,
        dash,
      );
    }

    final double a1 = -progress * math.pi * 2;
    canvas.drawCircle(
      center + Offset(math.cos(a1) * innerR, math.sin(a1) * innerR),
      4,
      Paint()..color = dotPrimary,
    );
    final double a2 = a1 + math.pi;
    canvas.drawCircle(
      center + Offset(math.cos(a2) * r, math.sin(a2) * r),
      3.5,
      Paint()..color = dotAccent,
    );
  }

  @override
  bool shouldRepaint(_OrbitRingPainter old) =>
      old.progress != progress ||
      old.ringColor != ringColor ||
      old.dashColor != dashColor;
}

/// Page 2: Core workbench features.
class _FeaturesPage extends StatelessWidget {
  const _FeaturesPage();

  static const List<(IconData, String, String)> _features =
      <(IconData, String, String)>[
        (
          Icons.dashboard_customize_outlined,
          'Configurable Home & cURL paste',
          'Reorder widgets, jump into open tabs or paste a cURL command',
        ),
        (
          Icons.explore_outlined,
          'Explore public APIs + QUERY',
          'Filter offline catalogue entries ready to send with one tap',
        ),
        (
          Icons.speed_rounded,
          'Network & Speed inspector',
          'Check throughput, DNS/TLS handshakes and configure HTTP proxies',
        ),
        (
          Icons.code_rounded,
          'Offline Dev tools',
          'JWT decoder with JSON beautify, Base64, hashes, timestamps and codecs',
        ),
        (
          Icons.sync_alt_rounded,
          'Backup & Postman import',
          'Export workspace JSON or import Postman collections cleanly',
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return _ScrollableWithFade(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _OnboardingEntrance(
            child: Text(
              'Built for fast API work',
              style: AppType.display.copyWith(fontSize: 32, color: c.onSurface),
            ),
          ),
          const SizedBox(height: Space.xl),
          for (int i = 0; i < _features.length; i++)
            _OnboardingEntrance(
              delay: Duration(milliseconds: 50 * (i + 1)),
              child: Padding(
                padding: const EdgeInsets.only(bottom: Space.row),
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    spacing: 14,
                    children: <Widget>[
                      Container(
                        width: IconSpec.tapTarget,
                        height: IconSpec.tapTarget,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.catContainer(i),
                          borderRadius: Radii.squircleR,
                        ),
                        child: Icon(
                          _features[i].$1,
                          size: IconSpec.size,
                          color: c.cat(i),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: <Widget>[
                            Text(
                              _features[i].$2,
                              style: AppType.titleMedium.copyWith(
                                color: c.onSurface,
                              ),
                            ),
                            Text(
                              _features[i].$3,
                              style: AppType.bodyMedium.copyWith(
                                color: c.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Page 3 (Part M): Make it yours - Light / Dark / System mode switch ONLY
/// with circular ThemeRipple reveal and live preview. No accent colour grid here.
class _SetupThemePage extends ConsumerStatefulWidget {
  const _SetupThemePage();

  @override
  ConsumerState<_SetupThemePage> createState() => _SetupThemePageState();
}

class _SetupThemePageState extends ConsumerState<_SetupThemePage> {
  Offset _pointerDown = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final ThemeMode mode = ref.watch(
      settingsProvider.select((AppSettings s) => s.themeMode),
    );

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (PointerDownEvent e) => _pointerDown = e.position,
      child: _ScrollableWithFade(
        center: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _OnboardingEntrance(
              child: Text(
                'Make it yours',
                style: AppType.display.copyWith(
                  fontSize: 34,
                  color: c.onSurface,
                ),
              ),
            ),
            const SizedBox(height: Space.sm),
            _OnboardingEntrance(
              delay: const Duration(milliseconds: 60),
              child: Text(
                'Choose your brightness mode. More colour families and text '
                'size live in Settings.',
                style: AppType.body.copyWith(color: c.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: Space.xl),
            const _OnboardingEntrance(
              delay: Duration(milliseconds: 120),
              child: SectionHeader(label: 'Appearance'),
            ),
            const SizedBox(height: Space.row),
            _OnboardingEntrance(
              delay: const Duration(milliseconds: 140),
              child: SegmentedToggle<ThemeMode>(
                options: const <(ThemeMode, String)>[
                  (ThemeMode.light, 'Light'),
                  (ThemeMode.dark, 'Dark'),
                  (ThemeMode.system, 'System'),
                ],
                selected: mode,
                showCheck: false,
                onChanged: (ThemeMode m) => ThemeRipple.of(context).run(
                  _pointerDown,
                  () => ref.read(settingsProvider.notifier).setThemeMode(m),
                ),
              ),
            ),
            const SizedBox(height: Space.xl),
            _OnboardingEntrance(
              delay: const Duration(milliseconds: 180),
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Space.sm,
                  children: <Widget>[
                    Text(
                      'WORKSPACE PREVIEW',
                      style: AppType.sectionHeader.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                    Row(
                      spacing: Space.sm,
                      children: <Widget>[
                        const MethodChip(HttpMethod.query),
                        Expanded(
                          child: Text(
                            'https://api.example.com/v1/search',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.monoTabular.copyWith(
                              color: c.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '200 OK · 64 ms · Local workspace ready',
                      style: AppType.monoLabel.copyWith(color: c.success),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingNavBar extends StatelessWidget {
  const _OnboardingNavBar({
    required this.currentPage,
    required this.pageCount,
    required this.showBack,
    required this.onBack,
    required this.primaryLabel,
    required this.onPrimary,
  });

  final int currentPage;
  final int pageCount;
  final bool showBack;
  final VoidCallback onBack;
  final String primaryLabel;
  final VoidCallback onPrimary;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final MotionLevel level = Motion.levelOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.screen,
        Space.md,
        Space.screen,
        Space.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: List<Widget>.generate(pageCount, (int i) {
              final bool active = i == currentPage;
              return AnimatedContainer(
                duration: level == MotionLevel.off
                    ? Duration.zero
                    : const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                width: active ? 24 : 8,
                height: 8,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: active ? c.primary : c.outlineStrong,
                  borderRadius: Radii.fullR,
                ),
              );
            }),
          ),
          const SizedBox(height: Space.lg),
          Row(
            children: <Widget>[
              if (showBack) ...<Widget>[
                AppIconButton(
                  icon: Icons.arrow_back_rounded,
                  semanticLabel: 'Back',
                  size: 56,
                  onPressed: onBack,
                ),
                const SizedBox(width: Space.md),
              ],
              Expanded(
                child: AppButton(
                  label: primaryLabel,
                  icon: Icons.arrow_forward_rounded,
                  iconTrails: true,
                  fullWidth: true,
                  onPressed: onPrimary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
