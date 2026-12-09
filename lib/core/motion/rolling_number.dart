import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'motion_level.dart';
import 'spring_curve.dart';

/// Rolling digit counter matching Kuber's `AnimatedAmount`: rolls changed
/// characters from right to left at Expressive (`300 ms` + `20 ms` stagger),
/// cross-fades at Subtle (`fxFast`), snaps at Off.
class RollingNumber extends StatefulWidget {
  const RollingNumber({
    required this.value,
    required this.format,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.animateIn = true,
    super.key,
  });

  final double value;
  final String Function(double) format;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool animateIn;

  @override
  State<RollingNumber> createState() => _RollingNumberState();
}

class _RollingNumberState extends State<RollingNumber> {
  late String _text;
  String _from = '';
  bool _up = true;
  bool _rolling = false;
  int _gen = 0;
  bool _started = false;

  Text _plain(String text) => Text(
    text,
    style: widget.style,
    textAlign: widget.textAlign,
    maxLines: widget.maxLines,
    overflow: widget.overflow,
  );

  @override
  void initState() {
    super.initState();
    _text = widget.format(widget.value);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.animateIn &&
        Motion.levelOf(context) == MotionLevel.expressive) {
      final String zero = widget.format(0);
      if (zero != _text) {
        _from = zero;
        _rolling = true;
        _up = widget.value >= 0;
      }
    }
  }

  @override
  void didUpdateWidget(RollingNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    final String next = widget.format(widget.value);
    if (next == _text) return;
    _from = _text;
    _text = next;
    _up = widget.value >= oldWidget.value;
    _rolling = Motion.levelOf(context) == MotionLevel.expressive;
    _gen++;
  }

  @override
  Widget build(BuildContext context) {
    final MotionLevel level = Motion.levelOf(context);
    if (level == MotionLevel.expressive && _rolling) {
      final TextStyle base = (widget.style ?? DefaultTextStyle.of(context).style)
          .copyWith(fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]);
      final AlignmentGeometry align = switch (widget.textAlign) {
        TextAlign.right || TextAlign.end => Alignment.centerRight,
        TextAlign.center => Alignment.center,
        _ => Alignment.centerLeft,
      };
      return RepaintBoundary(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: align,
          child: _RollingText(
            key: ValueKey<int>(_gen),
            from: _from,
            to: _text,
            up: _up,
            style: base,
            onDone: () {
              if (mounted) setState(() => _rolling = false);
            },
          ),
        ),
      );
    }
    if (level == MotionLevel.subtle) {
      return AnimatedSwitcher(
        duration: Motion.fxFast,
        switchInCurve: Motion.curveEffects,
        switchOutCurve: Motion.curveEffects,
        layoutBuilder: (Widget? cur, List<Widget> prev) => Stack(
          alignment: AlignmentDirectional.centerStart,
          children: <Widget>[...prev, ?cur],
        ),
        child: KeyedSubtree(
          key: ValueKey<String>(_text),
          child: _plain(_text),
        ),
      );
    }
    return _plain(_text);
  }
}

class _RollingText extends StatefulWidget {
  const _RollingText({
    required this.from,
    required this.to,
    required this.up,
    required this.style,
    this.onDone,
    super.key,
  });

  final String from;
  final String to;
  final bool up;
  final TextStyle style;
  final VoidCallback? onDone;

  @override
  State<_RollingText> createState() => _RollingTextState();
}

class _RollingTextState extends State<_RollingText>
    with TickerProviderStateMixin {
  late final AnimationController _roll;
  late final AnimationController _widthCtrl = AnimationController.unbounded(
    vsync: this,
  );
  late final List<(String?, String?)> _pairs;
  late final bool _widthChanges;
  bool _measured = false;
  List<double> _w0 = const <double>[];
  List<double> _w1 = const <double>[];

  @override
  void initState() {
    super.initState();
    final List<String> a = widget.from.characters.toList();
    final List<String> b = widget.to.characters.toList();
    final int n = a.length > b.length ? a.length : b.length;
    final List<(String?, String?)> pairs = <(String?, String?)>[];
    int changed = 0;
    for (int j = n - 1; j >= 0; j--) {
      final String? o = j < a.length ? a[a.length - 1 - j] : null;
      final String? c = j < b.length ? b[b.length - 1 - j] : null;
      pairs.add((o, c));
      if (o != c) changed++;
    }
    _pairs = pairs;
    _widthChanges = a.length != b.length;
    final Duration total =
        Motion.digitRoll +
        const Duration(milliseconds: 20) * (changed > 0 ? changed - 1 : 0);
    _roll = AnimationController(vsync: this, duration: total);
    _roll.addStatusListener((AnimationStatus s) {
      if (s == AnimationStatus.completed && !_widthCtrl.isAnimating) {
        widget.onDone?.call();
      }
    });
    _widthCtrl.value = 0;
    _roll.forward();
    if (_widthChanges) {
      _widthCtrl.springTo(1, Motion.springStandard).whenCompleteOrCancel(() {
        if (_roll.isCompleted) widget.onDone?.call();
      });
    }
  }

  @override
  void dispose() {
    _roll.dispose();
    _widthCtrl.dispose();
    super.dispose();
  }

  double _measure(String? ch) {
    if (ch == null) return 0;
    final TextPainter tp = TextPainter(
      text: TextSpan(text: ch, style: widget.style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final double w = tp.width;
    tp.dispose();
    return w;
  }

  @override
  Widget build(BuildContext context) {
    if (!_measured) {
      _measured = true;
      _w0 = <double>[for (final (String?, String?) p in _pairs) _measure(p.$1)];
      _w1 = <double>[for (final (String?, String?) p in _pairs) _measure(p.$2)];
    }
    final int total = _roll.duration!.inMicroseconds;
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_roll, _widthCtrl]),
      builder: (BuildContext context, _) {
        final List<Widget> children = <Widget>[];
        int rank = 0;
        final List<int> ranks = List<int>.filled(_pairs.length, 0);
        for (int i = _pairs.length - 1; i >= 0; i--) {
          if (_pairs[i].$1 != _pairs[i].$2) ranks[i] = rank++;
        }
        for (int i = 0; i < _pairs.length; i++) {
          final (String? o, String? c) = _pairs[i];
          final int delay =
              const Duration(milliseconds: 20).inMicroseconds * ranks[i];
          final double r = Motion.curveEffects.transform(
            ((_roll.value * total - delay) / Motion.digitRoll.inMicroseconds)
                .clamp(0.0, 1.0),
          );
          final double width = o == c
              ? _w1[i]
              : _w0[i] + (_w1[i] - _w0[i]) * _widthCtrl.value.clamp(0.0, 1.0);
          children.add(
            _DigitSlot(
              width: width,
              from: o,
              to: c,
              t: r,
              up: widget.up,
              style: widget.style,
            ),
          );
        }
        return Row(mainAxisSize: MainAxisSize.min, children: children);
      },
    );
  }
}

class _DigitSlot extends StatelessWidget {
  const _DigitSlot({
    required this.width,
    required this.from,
    required this.to,
    required this.t,
    required this.up,
    required this.style,
  });

  final double width;
  final String? from;
  final String? to;
  final double t;
  final bool up;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    if (from == to) return Text(to ?? '', style: style);
    final double dir = up ? 1.0 : -1.0;
    return SizedBox(
      width: width,
      child: ClipRect(
        child: Stack(
          alignment: AlignmentDirectional.centerStart,
          children: <Widget>[
            Opacity(opacity: 0, child: Text(to ?? from ?? '', style: style)),
            if (from != null)
              Positioned.fill(
                child: FractionalTranslation(
                  translation: Offset(0, -dir * t),
                  child: Opacity(
                    opacity: 1 - t,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(from!, style: style, softWrap: false),
                    ),
                  ),
                ),
              ),
            if (to != null)
              Positioned.fill(
                child: FractionalTranslation(
                  translation: Offset(0, dir * (1 - t)),
                  child: Opacity(
                    opacity: t,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(to!, style: style, softWrap: false),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
