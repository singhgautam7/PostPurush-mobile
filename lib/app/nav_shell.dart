import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/motion/motion.dart';
import '../core/theme/palette.dart';
import '../core/theme/tokens.dart';
import 'nav_bar.dart';

const int kSearchTab = 2;

/// Handles bottom navigation taps matching Kuber:
/// - Switching tabs slides via [BranchStack] + [WarmTab].
/// - Tapping the active tab scrolls its vertical scrollable back to the top
///   without resetting stack state. On Search, also focuses the search bar.
void onTabSelected(
  BuildContext context,
  StatefulNavigationShell shell,
  int index, {
  required String searchPath,
}) {
  if (index != shell.currentIndex) {
    shell.goBranch(index);
    return;
  }
  scrollTabToTop(shell.route.branches[index].navigatorKey.currentContext);
  if (index == kSearchTab) {
    context.go('$searchPath?focus=${DateTime.now().millisecondsSinceEpoch}');
  }
}

void scrollTabToTop(BuildContext? nav) {
  if (nav == null) return;
  Element? route;
  void findRoute(Element e) {
    if (e.widget is PrimaryScrollController) {
      route = e;
      return;
    }
    e.visitChildren(findRoute);
  }

  nav.visitChildElements(findRoute);
  ScrollPosition? pos;
  void findScrollable(Element e) {
    if (pos != null) return;
    if (e is StatefulElement && e.state is ScrollableState) {
      final ScrollableState s = e.state as ScrollableState;
      if (axisDirectionToAxis(s.axisDirection) == Axis.vertical) {
        pos = s.position;
        return;
      }
    }
    e.visitChildren(findScrollable);
  }

  route?.visitChildren(findScrollable);
  final ScrollPosition? p = pos;
  if (p == null || p.pixels <= p.minScrollExtent) return;
  if (Motion.levelOf(nav) == MotionLevel.off) {
    p.jumpTo(p.minScrollExtent);
    return;
  }
  final double screens = (p.pixels - p.minScrollExtent) / p.viewportDimension;
  final int ms = (250 + screens * 40).clamp(250, 800).round();
  unawaited(
    p.animateTo(
      p.minScrollExtent,
      duration: Duration(milliseconds: ms),
      curve: Curves.easeInOutSine,
    ),
  );
}

/// Top-level branches rendered side by side for smooth 300 ms slides and live
/// horizontal drag switching.
class BranchStack extends StatefulWidget {
  const BranchStack({
    required this.index,
    required this.onSelect,
    required this.children,
    super.key,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final List<Widget> children;

  static final ValueNotifier<int?> warming = ValueNotifier<int?>(null);

  @override
  State<BranchStack> createState() => _BranchStackState();
}

class _BranchStackState extends State<BranchStack>
    with SingleTickerProviderStateMixin {
  static const double _unseen = 1 / 255;

  late final AnimationController _cam = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );
  late Map<int, int> _strip = <int, int>{widget.index: widget.index};
  bool _dragging = false;

  @override
  void didUpdateWidget(BranchStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index == oldWidget.index) return;
    if (Motion.levelOf(context) == MotionLevel.off) {
      _rest();
      return;
    }
    _strip.putIfAbsent(widget.index, () {
      final int dir = widget.index > oldWidget.index ? 1 : -1;
      int at = _strip[oldWidget.index]! + dir;
      // Preserve any mid-flight visible branches by placing the new target
      // into the next free slot along the travel direction.
      while (_strip.containsValue(at)) {
        at += dir;
      }
      return at;
    });
    WidgetsBinding.instance.endOfFrame.then((_) {
      if (mounted && !_dragging) {
        _settle(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      }
    });
  }

  void _settle({Duration? duration, Curve curve = Curves.easeOut}) {
    final double to = _strip[widget.index]!.toDouble();
    if (duration != null) {
      _cam.animateTo(to, duration: duration, curve: curve).whenComplete(_trim);
    } else {
      unawaited(
        _cam
            .springTo(to, Motion.springStandard)
            .whenComplete(_trim)
            .catchError((_) {}),
      );
    }
  }

  void _trim() {
    if (!mounted || _dragging || _cam.isAnimating) return;
    setState(_rest);
  }

  void _rest() {
    _strip = <int, int>{widget.index: widget.index};
    _cam.value = widget.index.toDouble();
  }

  void _dragStart(DragStartDetails details) {
    if (Motion.levelOf(context) == MotionLevel.off) return;
    _cam.stop();
    final int at = _strip[widget.index]!;
    setState(() {
      _dragging = true;
      if (widget.index > 0) _place(widget.index - 1, at - 1);
      if (widget.index < widget.children.length - 1) {
        _place(widget.index + 1, at + 1);
      }
    });
  }

  void _place(int page, int at) {
    _strip
      ..remove(page)
      ..removeWhere((int _, int p) => p == at)
      ..[page] = at;
  }

  void _dragUpdate(DragUpdateDetails details) {
    if (!_dragging) return;
    final int at = _strip[widget.index]!;
    final double lo = at - (widget.index > 0 ? 1.0 : 0.0);
    final double hi =
        at + (widget.index < widget.children.length - 1 ? 1.0 : 0.0);
    _cam.value = (_cam.value - details.primaryDelta! / context.size!.width)
        .clamp(lo, hi);
  }

  void _dragEnd(DragEndDetails details) {
    final double v = details.primaryVelocity ?? 0;
    final int step = !_dragging
        ? (v.abs() < 240 ? 0 : (v < 0 ? 1 : -1))
        : v.abs() >= 240
        ? (v < 0 ? 1 : -1)
        : (_cam.value - _strip[widget.index]!).round().clamp(-1, 1);
    _dragging = false;
    final int next = widget.index + step;
    if (step != 0 && next >= 0 && next < widget.children.length) {
      AppHaptics.tick();
      widget.onSelect(next);
    } else {
      _settle();
    }
  }

  @override
  void dispose() {
    _cam.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onHorizontalDragStart: _dragStart,
    onHorizontalDragUpdate: _dragUpdate,
    onHorizontalDragEnd: _dragEnd,
    onHorizontalDragCancel: () {
      if (!_dragging) return;
      _dragging = false;
      _settle();
    },
    child: ValueListenableBuilder<int?>(
      valueListenable: BranchStack.warming,
      builder: (BuildContext context, int? warm, Widget? _) => Stack(
        fit: StackFit.expand,
        children: <Widget>[
          for (int i = 0; i < widget.children.length; i++) _page(i, warm),
        ],
      ),
    ),
  );

  Widget _page(int i, int? warm) {
    final bool active = i == widget.index;
    final int? at = _strip[i];
    return Offstage(
      offstage: at == null && i != warm,
      child: IgnorePointer(
        ignoring: !active,
        child: ExcludeSemantics(
          excluding: !active,
          child: ExcludeFocus(
            excluding: !active,
            child: AnimatedBuilder(
              animation: _cam,
              builder: (BuildContext _, Widget? child) => FractionalTranslation(
                translation: Offset(at == null ? 0 : at - _cam.value, 0),
                child: child,
              ),
              child: Opacity(
                opacity: at == null ? _unseen : 1,
                child: RepaintBoundary(
                  child: ColoredBox(
                    color: Theme.of(context).extension<AppColors>()?.surface ??
                        Theme.of(context).colorScheme.surface,
                    child: TickerMode(enabled: active, child: widget.children[i]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Builds, lays out, and paints a branch offstage when the app idles.
class WarmTab extends StatefulWidget {
  const WarmTab({
    required this.branch,
    required this.delay,
    required this.child,
    super.key,
  });

  final int branch;
  final Duration delay;
  final Widget child;

  @override
  State<WarmTab> createState() => _WarmTabState();
}

class _WarmTabState extends State<WarmTab> {
  bool _built = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, _tryWarm);
  }

  Future<void> _tryWarm() async {
    if (!mounted || _built) return;
    if (AppHaptics.scrolling ||
        SchedulerBinding.instance.transientCallbackCount > 0) {
      _timer = Timer(const Duration(milliseconds: 200), _tryWarm);
      return;
    }
    setState(() => _built = true);
    await WidgetsBinding.instance.endOfFrame;
    BranchStack.warming.value = widget.branch;
    await WidgetsBinding.instance.endOfFrame;
    if (BranchStack.warming.value == widget.branch) {
      BranchStack.warming.value = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (TickerMode.valuesOf(context).enabled) _built = true;
    return _built ? widget.child : const SizedBox.expand();
  }
}

final NotifierProvider<NavHidden, bool> navHiddenProvider =
    NotifierProvider<NavHidden, bool>(NavHidden.new);

class NavHidden extends Notifier<bool> {
  @override
  bool build() => false;

  void set({required bool hidden}) => state = hidden;
}

/// Hosts [BranchStack] pages, floating [NavPill], and contextual [NavFab].
class NavShell extends ConsumerStatefulWidget {
  const NavShell({
    required this.child,
    required this.index,
    required this.onSelect,
    required this.onAdd,
    required this.onAddLongPress,
    this.tabCount = 4,
    super.key,
  });

  final Widget child;
  final int index;
  final int tabCount;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;
  final VoidCallback onAddLongPress;

  @override
  ConsumerState<NavShell> createState() => _NavShellState();
}

class _NavShellState extends ConsumerState<NavShell>
    with TickerProviderStateMixin {
  late final AnimationController _hide = AnimationController(
    vsync: this,
    duration: Motion.navHide,
  );
  double _lastOffset = 0;

  @override
  void didUpdateWidget(NavShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index != oldWidget.index) {
      _lastOffset = 0;
      _hide.reverse();
    }
  }

  @override
  void dispose() {
    _hide.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical || n is! ScrollUpdateNotification) {
      return false;
    }
    final double offset = n.metrics.pixels;
    final double delta = offset - _lastOffset;
    if (delta.abs() < 2) return false;
    _lastOffset = offset;
    if (delta > 0 && offset > 24) {
      _hide.forward();
    } else if (delta < 0) {
      _hide.reverse();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final MotionLevel level = Motion.levelOf(context);
    final bool reduced = level != MotionLevel.expressive;
    final bool hidden = ref.watch(navHiddenProvider);
    final double bottomInset = MediaQuery.paddingOf(context).bottom;

    return PopScope(
      canPop: widget.index == 0,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) widget.onSelect(0);
      },
      child: Scaffold(
        // Keeps inner pages sensitive to keyboard insets cleanly.
        resizeToAvoidBottomInset: false,
        body: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: Stack(
            children: <Widget>[
              widget.child,
              Positioned(
                left: 0,
                right: 0,
                bottom: NavSpec.bottom + bottomInset,
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _hide,
                    builder: (BuildContext context, Widget? child) {
                      final double t = hidden ? 1.0 : _hide.value;
                      return Opacity(
                        opacity: (1 - t).clamp(0.0, 1.0),
                        child: Transform.translate(
                          offset: Offset(
                            0,
                            reduced ? 0 : NavSpec.hideTravel * t,
                          ),
                          child: IgnorePointer(
                            ignoring: t > 0.5,
                            child: child,
                          ),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: NavSpec.inset,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: Space.md,
                          children: <Widget>[
                            NavPill(
                              index: widget.index,
                              onSelect: widget.onSelect,
                            ),
                            NavFab(
                              onTap: widget.onAdd,
                              onLongPress: widget.onAddLongPress,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
