import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/motion/motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/palette.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_header.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/cards.dart';
import '../../../core/widgets/fields.dart';

/// Human name of a [FloatingHeaderMode].
String floatingHeaderName(FloatingHeaderMode mode) => switch (mode) {
  FloatingHeaderMode.always => 'Always',
  FloatingHeaderMode.scrollUp => 'When scrolling up',
  FloatingHeaderMode.scrollStop => 'When scrolling stops',
  FloatingHeaderMode.off => 'Off',
};

const List<FloatingHeaderMode> _pillModes = <FloatingHeaderMode>[
  FloatingHeaderMode.always,
  FloatingHeaderMode.scrollUp,
  FloatingHeaderMode.scrollStop,
];

/// Floating header setting sheet with a master switch and three live
/// mini-page previews demonstrating each scroll behaviour.
class FloatingHeaderSheet extends ConsumerStatefulWidget {
  const FloatingHeaderSheet({super.key});

  static Future<void> show(BuildContext context) => showAppSheet<void>(
    context: context,
    title: 'Floating header',
    subtitle: 'Turns the title bar into a compact pill as you scroll.',
    builder: (_) => const FloatingHeaderSheet(),
  );

  @override
  ConsumerState<FloatingHeaderSheet> createState() =>
      _FloatingHeaderSheetState();
}

class _FloatingHeaderSheetState extends ConsumerState<FloatingHeaderSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5550),
  );

  late FloatingHeaderMode _last = () {
    final FloatingHeaderMode cur = ref.read(floatingHeaderProvider);
    return cur == FloatingHeaderMode.off ? FloatingHeaderMode.always : cur;
  }();
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncLoop();
  }

  void _syncLoop() {
    final bool off = Motion.levelOf(context) == MotionLevel.off;
    final bool headerOn =
        ref.read(floatingHeaderProvider) != FloatingHeaderMode.off;
    _still = off || !headerOn;
    if (_still) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  void _choose(FloatingHeaderMode mode) {
    AppHaptics.tick();
    if (mode != FloatingHeaderMode.off) _last = mode;
    ref.read(floatingHeaderProvider.notifier).set(mode);
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final FloatingHeaderMode current = ref.watch(floatingHeaderProvider);
    final bool on = current != FloatingHeaderMode.off;
    final FloatingHeaderMode selected = on ? current : _last;
    final bool still = Motion.levelOf(context) == MotionLevel.off || !on;
    if (still != _still) {
      _still = still;
      if (_still) {
        _loop.stop();
      } else if (!_loop.isAnimating) {
        _loop.repeat();
      }
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        RowGroup(
          onSurface: true,
          children: <Widget>[
            SwitchRow(
              label: 'Floating header',
              note: on ? 'Turns into a pill on scroll' : 'Scrolls away with page',
              value: on,
              onChanged: (bool v) => _choose(v ? _last : FloatingHeaderMode.off),
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'SHOW THE PILL',
            style: AppType.sectionHeader.copyWith(color: c.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: Space.sm),
        for (final FloatingHeaderMode m in _pillModes) ...<Widget>[
          _OptionCard(
            label: floatingHeaderName(m),
            selected: on && selected == m,
            enabled: on,
            onTap: () => _choose(m),
            preview: _MiniPage(
              mode: on ? m : FloatingHeaderMode.off,
              loop: _loop,
              still: _still,
            ),
          ),
          if (m != _pillModes.last) const SizedBox(height: Space.sm),
        ],
      ],
    );
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
    required this.preview,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  final Widget preview;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final RoundedRectangleBorder shape = RoundedRectangleBorder(
      borderRadius: Radii.cardR,
      side: BorderSide(
        color: selected ? c.primary : c.outline,
        width: selected ? 2 : 1,
      ),
    );
    return Opacity(
      opacity: enabled ? 1 : 0.38,
      child: Semantics(
        container: true,
        excludeSemantics: true,
        button: true,
        enabled: enabled,
        selected: selected,
        label: '$label, live header preview',
        onTap: enabled ? onTap : null,
        child: Pressable(
          kind: PressKind.card,
          enabled: enabled,
          child: Material(
            color: selected ? c.primaryContainer : c.surface,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              enableFeedback: false,
              borderRadius: Radii.cardR,
              overlayColor: rowPressedLayer(c),
              onTap: enabled ? onTap : null,
              child: Padding(
                padding: selected
                    ? const EdgeInsets.fromLTRB(3, 3, 11, 11)
                    : const EdgeInsets.fromLTRB(4, 4, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        children: <Widget>[
                          SizedBox(
                            width: 40,
                            height: 40,
                            child: Icon(
                              selected
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              size: 22,
                              color: selected ? c.primary : c.iconMuted,
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          Expanded(
                            child: Text(
                              label,
                              style: AppType.titleMedium.copyWith(
                                color: selected
                                    ? c.onPrimaryContainer
                                    : c.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: Space.sm),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: preview,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const List<(int, double)> _script = <(int, double)>[
  (500, 0),
  (1600, 300),
  (2500, 300),
  (2950, 220),
  (3850, 220),
  (4850, 0),
  (5550, 0),
];

double _scriptOffset(double t) {
  final double ms = t * 5550;
  int t0 = 0;
  double y0 = 0.0;
  for (final (int t1, double y1) in _script) {
    if (ms <= t1) {
      if (y1 == y0) return y0;
      return y0 +
          (y1 - y0) * Curves.easeInOutCubic.transform((ms - t0) / (t1 - t0));
    }
    t0 = t1;
    y0 = y1;
  }
  return 0;
}

class _MiniPage extends StatefulWidget {
  const _MiniPage({
    required this.mode,
    required this.loop,
    required this.still,
  });

  final FloatingHeaderMode mode;
  final Animation<double> loop;
  final bool still;

  @override
  State<_MiniPage> createState() => _MiniPageState();
}

class _MiniPageState extends State<_MiniPage> {
  final ScrollController _sc = ScrollController();

  @override
  void initState() {
    super.initState();
    widget.loop.addListener(_tick);
    if (widget.still) _settle();
  }

  @override
  void didUpdateWidget(_MiniPage old) {
    super.didUpdateWidget(old);
    if (widget.still && !old.still) _settle();
  }

  void _settle() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && widget.still && _sc.hasClients) _sc.jumpTo(300);
  });

  void _tick() {
    if (!widget.still && _sc.hasClients) {
      _sc.jumpTo(_scriptOffset(widget.loop.value));
    }
  }

  @override
  void dispose() {
    widget.loop.removeListener(_tick);
    _sc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final MediaQueryData mq = MediaQuery.of(context);
    const EdgeInsets top = EdgeInsets.only(top: 16);
    return ExcludeSemantics(
      child: IgnorePointer(
        child: Container(
          width: 300,
          height: 72,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: Radii.cardR,
            border: Border.all(color: c.outline),
          ),
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: 360,
            maxWidth: 360,
            minHeight: 553,
            maxHeight: 553,
            child: Transform.scale(
              scale: 300 / 360,
              alignment: Alignment.topLeft,
              child: MediaQuery(
                data: mq.copyWith(
                  size: const Size(360, 553),
                  padding: top,
                  viewPadding: top,
                  viewInsets: EdgeInsets.zero,
                  textScaler: TextScaler.noScaling,
                ),
                child: Material(
                  color: c.surface,
                  child: HeaderPage(
                    preview: HeaderPreview(mode: widget.mode),
                    header: AppHeader(
                      title: 'Explore',
                      onBack: () {},
                      actions: <Widget>[
                        AppIconButton(
                          icon: Icons.casino_outlined,
                          semanticLabel: '',
                          onPressed: () {},
                        ),
                      ],
                    ),
                    body: ListView(
                      controller: _sc,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.screen,
                      ),
                      children: <Widget>[
                        HeaderPage.gap(),
                        for (int i = 0; i < 12; i++) _row(c, i),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static Widget _row(AppColors c, int i) {
    const Radius r = Radius.circular(Radii.card);
    const Radius s = Radius.circular(4);
    final BorderRadius radius = BorderRadius.vertical(
      top: i % 4 == 0 ? r : s,
      bottom: i % 4 == 3 ? r : s,
    );
    return Container(
      height: 60,
      margin: EdgeInsets.only(bottom: i % 4 == 3 ? 20 : 2),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: radius,
        border: Border.all(color: c.outline),
      ),
      child: Row(
        spacing: 16,
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.catContainer(i),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: <Widget>[
                Container(
                  width: 96 + (i % 3) * 28.0,
                  height: 11,
                  decoration: BoxDecoration(
                    color: c.onSurface.withValues(alpha: 0.16),
                    borderRadius: Radii.fullR,
                  ),
                ),
                Container(
                  width: 58 + (i % 2) * 24.0,
                  height: 8,
                  decoration: BoxDecoration(
                    color: c.onSurfaceVariant.withValues(alpha: 0.16),
                    borderRadius: Radii.fullR,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
