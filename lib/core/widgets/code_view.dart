import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../models/environment.dart';
import '../motion/motion.dart';
import '../theme/app_theme.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'variable_text.dart';

/// One rendered line of code: its number, its spans, and whether it opens a
/// node that can be folded.
class CodeLine {
  const CodeLine({
    required this.number,
    required this.spans,
    this.foldPath,
    this.folded = false,
    this.text = '',
  });

  final int number;
  final List<InlineSpan> spans;

  /// The path of the node this line opens, or null when it opens nothing.
  /// Tapping the line toggles that path.
  final String? foldPath;
  final bool folded;

  /// The plain text of the line, for copy.
  final String text;
}

/// Turns a JSON document into foldable, coloured lines.
///
/// Built from the decoded value rather than from the raw text, which is what
/// makes "{ 3 keys }" possible: a folded node knows how many children it has
/// and how many line numbers to skip.
class JsonOutline {
  JsonOutline._(this.lines, this.valid, this.raw);

  /// Null [folded] folds nothing. Set [compact] to render valid JSON on one
  /// colored line without re-indenting.
  factory JsonOutline.of(
    String source, {
    required AppColors colors,
    required TextStyle base,
    Set<String> folded = const <String>{},
    Environment? env,
    bool raw = false,
    bool compact = false,
  }) {
    // Raw means the bytes as they came back, so it is never re-indented.
    final Object? root = raw ? null : _tryDecode(source);
    if (root == null) {
      return JsonOutline._(
        _plainLines(source, colors: colors, base: base, env: env),
        false,
        source,
      );
    }
    final _Emitter emitter = _Emitter(
      colors: colors,
      base: base,
      folded: folded,
      env: env,
    );
    if (compact) {
      final List<InlineSpan> spans = <InlineSpan>[];
      emitter.compactValue(root, spans);
      return JsonOutline._(
        <CodeLine>[CodeLine(number: 1, spans: spans, text: jsonEncode(root))],
        true,
        source,
      );
    }
    emitter.value(root, path: r'$', indent: 0, suffix: '');
    return JsonOutline._(emitter.lines, true, source);
  }

  final List<CodeLine> lines;

  /// False when the body is not JSON, so the viewer offers Raw rather than
  /// Pretty and never claims to have parsed something it did not.
  final bool valid;
  final String raw;

  /// Whether [source] parses, without building a single span for it.
  ///
  /// The body editor asks this on every keystroke. Building the outline to
  /// find out meant colouring the whole document twice per character.
  static bool isValid(String source) => _tryDecode(source) != null;

  static Object? _tryDecode(String source) {
    if (source.trim().isEmpty) return null;
    try {
      return jsonDecode(source);
    } on FormatException {
      return null;
    }
  }

  static List<CodeLine> _plainLines(
    String source, {
    required AppColors colors,
    required TextStyle base,
    Environment? env,
  }) {
    final List<String> raw = const LineSplitter().convert(source);
    return <CodeLine>[
      for (int i = 0; i < raw.length; i++)
        CodeLine(
          number: i + 1,
          text: raw[i],
          spans: VariableText.spans(
            text: raw[i],
            env: env,
            colors: colors,
            base: base.copyWith(color: colors.onSurface),
          ),
        ),
    ];
  }
}

class _Emitter {
  _Emitter({
    required this.colors,
    required this.base,
    required this.folded,
    this.env,
  });

  final AppColors colors;
  final TextStyle base;
  final Set<String> folded;
  final Environment? env;

  final List<CodeLine> lines = <CodeLine>[];

  /// Line numbers keep counting through a folded node, so the numbers jump
  /// exactly as the board shows (5 then 9).
  int _number = 1;

  static const String _indentUnit = '  ';

  TextStyle get _punc => base.copyWith(color: colors.synPunctuation);

  void compactValue(Object? value, List<InlineSpan> out) {
    if (value is Map<String, dynamic>) {
      out.add(TextSpan(text: '{', style: _punc));
      final List<String> keys = value.keys.toList();
      for (int i = 0; i < keys.length; i++) {
        out.add(
          TextSpan(
            text: jsonEncode(keys[i]),
            style: base.copyWith(color: colors.synKey),
          ),
        );
        out.add(TextSpan(text: ':', style: _punc));
        compactValue(value[keys[i]], out);
        if (i < keys.length - 1) out.add(TextSpan(text: ',', style: _punc));
      }
      out.add(TextSpan(text: '}', style: _punc));
      return;
    }
    if (value is List<Object?>) {
      out.add(TextSpan(text: '[', style: _punc));
      for (int i = 0; i < value.length; i++) {
        compactValue(value[i], out);
        if (i < value.length - 1) out.add(TextSpan(text: ',', style: _punc));
      }
      out.add(TextSpan(text: ']', style: _punc));
      return;
    }
    out.addAll(_scalarSpans(value));
  }

  /// Emits [value], which may be a scalar, a map or a list.
  void value(
    Object? value, {
    required String path,
    required int indent,
    required String suffix,
    String? key,
  }) {
    final String pad = _indentUnit * indent;
    final List<InlineSpan> head = <InlineSpan>[
      TextSpan(text: pad, style: _punc),
      if (key != null) ...<InlineSpan>[
        TextSpan(
          text: '"$key"',
          style: base.copyWith(color: colors.synKey),
        ),
        TextSpan(text: ': ', style: _punc),
      ],
    ];

    if (value is Map<String, dynamic>) {
      _container(
        open: '{',
        close: '}',
        summary: _plural(value.length, 'key'),
        head: head,
        path: path,
        indent: indent,
        suffix: suffix,
        children: () {
          final List<String> keys = value.keys.toList();
          for (int i = 0; i < keys.length; i++) {
            this.value(
              value[keys[i]],
              key: keys[i],
              path: '$path.${keys[i]}',
              indent: indent + 1,
              suffix: i == keys.length - 1 ? '' : ',',
            );
          }
        },
      );
      return;
    }
    if (value is List<Object?>) {
      _container(
        open: '[',
        close: ']',
        summary: _plural(value.length, 'item'),
        head: head,
        path: path,
        indent: indent,
        suffix: suffix,
        children: () {
          for (int i = 0; i < value.length; i++) {
            this.value(
              value[i],
              path: '$path[$i]',
              indent: indent + 1,
              suffix: i == value.length - 1 ? '' : ',',
            );
          }
        },
      );
      return;
    }

    lines.add(
      CodeLine(
        number: _number++,
        text:
            '$pad${key == null ? '' : '"$key": '}${_scalarText(value)}$suffix',
        spans: <InlineSpan>[
          ...head,
          ..._scalarSpans(value),
          if (suffix.isNotEmpty) TextSpan(text: suffix, style: _punc),
        ],
      ),
    );
  }

  void _container({
    required String open,
    required String close,
    required String summary,
    required List<InlineSpan> head,
    required String path,
    required int indent,
    required String suffix,
    required void Function() children,
  }) {
    final bool isFolded = folded.contains(path);
    lines.add(
      CodeLine(
        number: _number++,
        foldPath: path,
        folded: isFolded,
        text: '${_indentUnit * indent}$open',
        spans: <InlineSpan>[
          ...head,
          if (!isFolded) TextSpan(text: open, style: _punc),
          if (isFolded) ...<InlineSpan>[
            // The board draws a folded node's summary as a small tinted chip,
            // so it reads as a placeholder rather than as more code.
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: Radii.chipR,
                ),
                child: Text(
                  '$open $summary $close',
                  style: base.copyWith(color: colors.onSurfaceVariant),
                ),
              ),
            ),
            if (suffix.isNotEmpty) TextSpan(text: suffix, style: _punc),
          ],
        ],
      ),
    );
    if (isFolded) {
      // Count the lines the fold hides so the next number is still right.
      _number += _countLines(summary);
      return;
    }
    children();
    lines.add(
      CodeLine(
        number: _number++,
        text: '${_indentUnit * indent}$close$suffix',
        spans: <InlineSpan>[
          TextSpan(text: _indentUnit * indent, style: _punc),
          TextSpan(text: close, style: _punc),
          if (suffix.isNotEmpty) TextSpan(text: suffix, style: _punc),
        ],
      ),
    );
  }

  /// A folded node hides its children and its closing brace. The child count
  /// is in the summary, which is where it was already computed.
  int _countLines(String summary) {
    final int? n = int.tryParse(summary.split(' ').first);
    return n == null ? 1 : n + 1;
  }

  static String _plural(int n, String noun) =>
      '$n ${n == 1 ? noun : '${noun}s'}';

  List<InlineSpan> _scalarSpans(Object? value) {
    if (value is String) {
      // A string value can hold a variable, and it should read as one.
      final String quoted = jsonEncode(value);
      return VariableText.spans(
        text: quoted,
        env: env,
        colors: colors,
        base: base.copyWith(color: colors.synString),
      );
    }
    if (value is num) {
      return <InlineSpan>[
        TextSpan(
          text: '$value',
          style: base.copyWith(color: colors.synNumber),
        ),
      ];
    }
    return <InlineSpan>[
      TextSpan(
        text: value == null ? 'null' : '$value',
        style: base.copyWith(color: colors.synLiteral),
      ),
    ];
  }

  static String _scalarText(Object? value) =>
      value is String ? jsonEncode(value) : '$value';
}

/// The response body and the request body editor's preview: line numbers in a
/// 40dp gutter, coloured spans, and a tap to fold a node.
///
/// The list is virtualised. A 5 MB response is thousands of lines, and
/// building them all as widgets is the difference between a scroll and a
/// stutter.
class CodeView extends StatefulWidget {
  const CodeView({
    required this.source,
    this.env,
    this.wrap = false,
    this.foldable = true,
    this.padding = const EdgeInsets.symmetric(vertical: Space.md),
    this.maxLines,
    super.key,
  });

  final String source;
  final Environment? env;

  /// Soft-wrap long lines instead of scrolling sideways, which is what the
  /// board's `wrap_text` toggle does on an error body.
  final bool wrap;
  final bool foldable;
  final EdgeInsetsGeometry padding;

  /// Caps the rendered lines, for the docs' example blocks.
  final int? maxLines;

  @override
  State<CodeView> createState() => _CodeViewState();
}

class _CodeViewState extends State<CodeView> {
  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: <Widget>[
      SliverPadding(
        padding: widget.padding,
        sliver: SliverCodeView(
          source: widget.source,
          env: widget.env,
          wrap: widget.wrap,
          foldable: widget.foldable,
          maxLines: widget.maxLines,
        ),
      ),
    ],
  );
}

/// One search match inside [SliverCodeView].
class CodeSearchMatch {
  const CodeSearchMatch({
    required this.lineIndex,
    required this.start,
    required this.end,
  });

  final int lineIndex;
  final int start;
  final int end;
}

/// The same lines as a sliver, so a code body can share one scroll view with
/// whatever sits above it. That is what lets the response sheet be a real
/// draggable sheet: the drag and the body scroll have to be one gesture.
class SliverCodeView extends StatefulWidget {
  const SliverCodeView({
    required this.source,
    this.env,
    this.wrap = false,
    this.foldable = true,
    this.raw = false,
    this.maxLines,
    this.searchQuery = '',
    this.activeMatchIndex = 0,
    this.verticalController,
    this.onMatchCountChanged,
    super.key,
  });

  final String source;
  final Environment? env;
  final bool wrap;
  final bool foldable;

  /// Show the body as it came back, without parsing or re-indenting it.
  final bool raw;
  final int? maxLines;

  /// Optional search query highlighted across all visible lines without
  /// filtering lines out.
  final String searchQuery;

  /// Zero-based index of the active highlighted match across all matches.
  final int activeMatchIndex;

  /// Scroll controller of the enclosing [CustomScrollView] so stepping
  /// through matches scrolls off-screen lines into view.
  final ScrollController? verticalController;

  /// Notified whenever the total match count in visible lines changes.
  final ValueChanged<int>? onMatchCountChanged;

  @override
  State<SliverCodeView> createState() => _SliverCodeViewState();
}

class _SliverCodeViewState extends State<SliverCodeView>
    with SingleTickerProviderStateMixin {
  final Set<String> _folded = <String>{};

  /// How far the block is scrolled sideways, shared by every line.
  double _offsetX = 0;
  double _overflowX = 0;
  double _lastAvailable = 0;
  double _lastPrecedingExtent = 0;
  late final AnimationController _bounceX = AnimationController.unbounded(
    vsync: this,
  )..addListener(() {
      if (mounted) setState(() => _offsetX = _bounceX.value);
    });

  static const double _maxOverscroll = 36;

  /// The height of one line, measured from the shared style.
  double _lineHeight = 0;

  JsonOutline? _outline;
  _OutlineKey? _key;

  /// Bumped on a fold, which is the one input the key cannot see by value.
  int _folds = 0;

  /// The width of the longest line, measured with the outline rather than on
  /// every layout pass, and refined from actual laid-out line widgets.
  double _widest = 0;
  double _pendingObservedWidth = 0;
  bool _widthUpdateScheduled = false;

  String _cachedMatchQuery = '';
  int _cachedMatchLineHash = 0;
  List<CodeSearchMatch> _matches = const <CodeSearchMatch>[];
  int _lastReportedMatches = -1;
  bool _matchCountReportScheduled = false;
  bool _scrollPending = false;
  final GlobalKey _activeLineKey = GlobalKey();

  @override
  void dispose() {
    _bounceX.dispose();
    super.dispose();
  }

  void _dragStart(DragStartDetails details) {
    _bounceX.stop();
  }

  void _drag(DragUpdateDetails details) {
    if (_overflowX <= 0) return;
    final double raw = _offsetX - details.delta.dx;
    double next = raw;
    if (raw < 0) {
      next = (raw * 0.35).clamp(-_maxOverscroll, 0.0);
    } else if (raw > _overflowX) {
      final double extra = raw - _overflowX;
      next = _overflowX + (extra * 0.35).clamp(0.0, _maxOverscroll);
    }
    setState(() => _offsetX = next);
  }

  void _dragEnd(DragEndDetails details) {
    if (_offsetX >= 0 && _offsetX <= _overflowX) return;
    final double target = _offsetX.clamp(0.0, _overflowX);
    if (Motion.levelOf(context) == MotionLevel.off) {
      setState(() => _offsetX = target);
      return;
    }
    _bounceX.value = _offsetX;
    _bounceX.springTo(target, Motion.springDefault).catchError((_) {});
  }

  void _onObservedLineWidth(double width) {
    if (width <= _widest + 0.5) return;
    if (width > _pendingObservedWidth) _pendingObservedWidth = width;
    if (_widthUpdateScheduled) return;
    _widthUpdateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _widthUpdateScheduled = false;
      if (!mounted) return;
      if (_pendingObservedWidth > _widest + 0.5) {
        setState(() => _widest = _pendingObservedWidth);
      }
      _pendingObservedWidth = 0;
    });
  }

  @override
  void didUpdateWidget(SliverCodeView old) {
    super.didUpdateWidget(old);
    // A new body is a new document; keeping the old fold state would collapse
    // nodes that have nothing to do with it.
    if (old.source != widget.source || old.raw != widget.raw) {
      _folded.clear();
      _bounceX.stop();
      _offsetX = 0;
      _pendingObservedWidth = 0;
    }
    if (old.searchQuery != widget.searchQuery ||
        old.activeMatchIndex != widget.activeMatchIndex ||
        old.source != widget.source ||
        old.raw != widget.raw ||
        old.wrap != widget.wrap) {
      if (widget.searchQuery.trim().isNotEmpty) {
        _scheduleScrollToActiveMatch();
      }
    }
  }

  void _scheduleReportMatchCount(int count) {
    if (_lastReportedMatches == count) return;
    _lastReportedMatches = count;
    if (widget.onMatchCountChanged == null || _matchCountReportScheduled) {
      return;
    }
    _matchCountReportScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _matchCountReportScheduled = false;
      if (mounted) widget.onMatchCountChanged?.call(_lastReportedMatches);
    });
  }

  void _scheduleScrollToActiveMatch() {
    if (_scrollPending) return;
    _scrollPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollPending = false;
      if (mounted) _scrollToActiveMatch();
    });
  }

  Future<void> _scrollToActiveMatch() async {
    if (!mounted || _matches.isEmpty) return;
    final int idx = widget.activeMatchIndex.clamp(0, _matches.length - 1);
    final CodeSearchMatch match = _matches[idx];
    final List<CodeLine>? lines = _visibleLines();
    if (lines == null || match.lineIndex >= lines.length) return;

    // Scroll horizontally first so unwrapped lines frame the matched token.
    if (!widget.wrap && _lastAvailable > 0 && _overflowX > 0) {
      final CodeLine line = lines[match.lineIndex];
      final DefaultTextStyle dts = DefaultTextStyle.of(context);
      final TextScaler scaler = MediaQuery.textScalerOf(context);
      final TextDirection dir = Directionality.of(context);
      final double startPx = _measureSubspanWidth(
        line.spans,
        match.start,
        defaultStyle: dts.style,
        dir: dir,
        scaler: scaler,
      );
      final double endPx = _measureSubspanWidth(
        line.spans,
        match.end,
        defaultStyle: dts.style,
        dir: dir,
        scaler: scaler,
      );
      if (startPx < _offsetX + Space.md ||
          endPx > _offsetX + _lastAvailable - Space.lg) {
        final double targetX =
            (startPx - _lastAvailable * 0.25).clamp(0.0, _overflowX);
        if (Motion.levelOf(context) == MotionLevel.off) {
          setState(() => _offsetX = targetX);
        } else {
          _bounceX.stop();
          _bounceX.value = _offsetX;
          await _bounceX
              .animateTo(
                targetX,
                duration: Motion.of(context, Motion.fast),
                curve: Motion.curveOf(context, Motion.decelerate),
              )
              .catchError((_) {});
        }
      }
    }

    if (!mounted) return;
    final BuildContext? activeCtx = _activeLineKey.currentContext;
    if (activeCtx != null && activeCtx.mounted) {
      await Scrollable.ensureVisible(
        activeCtx,
        duration: Motion.of(context, Motion.fxDefault),
        curve: Motion.curveOf(context, Motion.decelerate),
        alignment: 0.35,
      );
      return;
    }
    final ScrollController? vc = widget.verticalController;
    if (vc == null || !vc.hasClients) return;
    final double lineStep = _lineHeight > 0 ? _lineHeight : 22.0;
    final double avgWrapFactor = widget.wrap ? 1.6 : 1.0;
    final double viewport = vc.position.viewportDimension;
    final double targetY =
        (_lastPrecedingExtent +
                match.lineIndex * lineStep * avgWrapFactor -
                viewport * 0.35)
            .clamp(
              vc.position.minScrollExtent,
              vc.position.maxScrollExtent,
            );
    await vc.animateTo(
      targetY,
      duration: Motion.of(context, Motion.fxDefault),
      curve: Motion.curveOf(context, Motion.decelerate),
    );
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final BuildContext? postCtx = _activeLineKey.currentContext;
      if (postCtx != null && postCtx.mounted) {
        Scrollable.ensureVisible(
          postCtx,
          duration: Motion.of(context, Motion.fast),
          curve: Motion.curveOf(context, Motion.decelerate),
          alignment: 0.35,
        );
      }
    });
  }

  List<CodeLine>? _visibleLines() {
    final JsonOutline? outline = _outline;
    if (outline == null) return null;
    return widget.maxLines == null
        ? outline.lines
        : outline.lines.take(widget.maxLines!).toList(growable: false);
  }

  void _ensureMatches(List<CodeLine> lines) {
    final String needle = widget.searchQuery.trim().toLowerCase();
    final int linesHash = Object.hash(
      lines.length,
      _key,
      widget.maxLines,
    );
    if (needle == _cachedMatchQuery && linesHash == _cachedMatchLineHash) {
      _scheduleReportMatchCount(_matches.length);
      return;
    }
    _cachedMatchQuery = needle;
    _cachedMatchLineHash = linesHash;
    if (needle.isEmpty) {
      _matches = const <CodeSearchMatch>[];
      _scheduleReportMatchCount(0);
      return;
    }
    final List<CodeSearchMatch> found = <CodeSearchMatch>[];
    for (int i = 0; i < lines.length; i++) {
      final String plain = _spansPlainText(lines[i].spans).toLowerCase();
      int at = 0;
      while (true) {
        final int idx = plain.indexOf(needle, at);
        if (idx < 0) break;
        found.add(
          CodeSearchMatch(
            lineIndex: i,
            start: idx,
            end: idx + needle.length,
          ),
        );
        at = idx + needle.length;
      }
    }
    _matches = found;
    _scheduleReportMatchCount(found.length);
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final TextStyle base = AppType.monoCode;
    final TextStyle defaultStyle = DefaultTextStyle.of(context).style;
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final TextDirection dir = Directionality.of(context);
    final _OutlineKey key = _OutlineKey(
      source: widget.source,
      raw: widget.raw,
      folds: widget.foldable ? _folds : 0,
      colors: c,
      env: widget.env,
      scaler: scaler,
      defaultStyle: defaultStyle,
    );
    if (_outline == null || key != _key) {
      _outline = JsonOutline.of(
        widget.source,
        colors: c,
        base: base,
        folded: widget.foldable ? _folded : const <String>{},
        env: widget.env,
        raw: widget.raw,
      );
      _key = key;
      _pendingObservedWidth = 0;
      final (double widest, double height) = _measure(
        _outline!.lines,
        base,
        defaultStyle: defaultStyle,
        scaler: scaler,
        dir: dir,
      );
      _widest = widest;
      _lineHeight = height;
    }
    final JsonOutline outline = _outline!;
    final List<CodeLine> lines = widget.maxLines == null
        ? outline.lines
        : outline.lines.take(widget.maxLines!).toList(growable: false);
    _ensureMatches(lines);
    final Map<int, List<(int, CodeSearchMatch)>> matchesByLine =
        <int, List<(int, CodeSearchMatch)>>{};
    for (int i = 0; i < _matches.length; i++) {
      final CodeSearchMatch m = _matches[i];
      (matchesByLine[m.lineIndex] ??= <(int, CodeSearchMatch)>[]).add((i, m));
    }
    final int clampedActive = _matches.isEmpty
        ? -1
        : widget.activeMatchIndex.clamp(0, _matches.length - 1);
    final int? activeLineIdx =
        clampedActive >= 0 ? _matches[clampedActive].lineIndex : null;

    if (widget.wrap) {
      return SliverLayoutBuilder(
        builder: (BuildContext context, SliverConstraints constraints) {
          _lastPrecedingExtent = constraints.precedingScrollExtent;
          _lastAvailable = constraints.crossAxisExtent - _gutter;
          return SliverList.builder(
            itemCount: lines.length,
            itemBuilder: (BuildContext context, int i) => _Line(
              key: activeLineIdx == i ? _activeLineKey : null,
              line: lines[i],
              wrap: true,
              lineMatches: matchesByLine[i],
              activeMatchGlobalIndex: clampedActive,
              onToggleFold: _toggle,
            ),
          );
        },
      );
    }

    // How far the widest line runs past the viewport plus trailing end space.
    return SliverLayoutBuilder(
      builder: (BuildContext context, SliverConstraints constraints) {
        _lastPrecedingExtent = constraints.precedingScrollExtent;
        final double available = constraints.crossAxisExtent - _gutter;
        _lastAvailable = available;
        _overflowX = math.max(0, _widest + Space.lg - available);
        if (_offsetX > _overflowX + _maxOverscroll) _offsetX = _overflowX;
        return SliverList.builder(
          itemCount: lines.length,
          itemBuilder: (BuildContext context, int i) => _Line(
            key: activeLineIdx == i ? _activeLineKey : null,
            line: lines[i],
            wrap: false,
            offsetX: _offsetX,
            height: _lineHeight,
            lineMatches: matchesByLine[i],
            activeMatchGlobalIndex: clampedActive,
            onWidthMeasured: _onObservedLineWidth,
            onHorizontalDragStart: _overflowX > 0 ? _dragStart : null,
            onHorizontalDrag: _overflowX > 0 ? _drag : null,
            onHorizontalDragEnd: _overflowX > 0 ? _dragEnd : null,
            onToggleFold: _toggle,
          ),
        );
      },
    );
  }

  void Function(String)? get _toggle => widget.foldable ? _toggleFold : null;

  void _toggleFold(String path) => setState(() {
    if (!_folded.remove(path)) _folded.add(path);
    // The key cannot see inside the set, so the version stands in for it.
    _folds++;
  });

  /// The number column plus the fold caret.
  static const double _gutter = 52;

  /// Measures top widest candidates using exact [defaultStyle] + line spans
  /// so Skia metrics match the rendered [Text.rich] lines from frame 1.
  (double, double) _measure(
    List<CodeLine> lines,
    TextStyle base, {
    required TextStyle defaultStyle,
    required TextScaler scaler,
    required TextDirection dir,
  }) {
    if (lines.isEmpty) {
      final TextPainter emptyPainter = TextPainter(
        text: TextSpan(text: ' ', style: defaultStyle.merge(base)),
        textDirection: dir,
        textScaler: scaler,
      )..layout();
      final (double, double) out = (emptyPainter.width, emptyPainter.height);
      emptyPainter.dispose();
      return out;
    }

    // Measure height using a single plain sample line, and measure width across
    // the top candidate lines (both longest by char count and widest candidates).
    final List<CodeLine> sorted = List<CodeLine>.of(lines)
      ..sort((CodeLine a, CodeLine b) => b.text.length.compareTo(a.text.length));
    final List<CodeLine> candidates = sorted.take(12).toList(growable: false);

    double widest = 0;
    double lineHeight = 0;
    for (final CodeLine line in candidates) {
      final bool hasWidgetSpan = line.spans.any((InlineSpan s) => s is! TextSpan);
      if (hasWidgetSpan) {
        final TextPainter p = TextPainter(
          text: TextSpan(
            text: '${line.text} { 999 items }',
            style: defaultStyle.merge(base),
          ),
          textDirection: dir,
          textScaler: scaler,
        )..layout();
        if (p.width > widest) widest = p.width;
        if (lineHeight == 0) lineHeight = p.height;
        p.dispose();
      } else {
        final TextPainter p = TextPainter(
          text: TextSpan(
            style: defaultStyle,
            children: line.spans,
          ),
          textDirection: dir,
          textScaler: scaler,
        )..layout();
        if (p.width > widest) widest = p.width;
        if (lineHeight == 0) lineHeight = p.height;
        p.dispose();
      }
    }
    if (lineHeight == 0) {
      final TextPainter fallback = TextPainter(
        text: TextSpan(text: ' ', style: defaultStyle.merge(base)),
        textDirection: dir,
        textScaler: scaler,
      )..layout();
      lineHeight = fallback.height;
      fallback.dispose();
    }
    return (widest, lineHeight);
  }

  static double _measureSubspanWidth(
    List<InlineSpan> spans,
    int charEnd, {
    required TextStyle defaultStyle,
    required TextDirection dir,
    required TextScaler scaler,
  }) {
    if (charEnd <= 0) return 0;
    final List<InlineSpan> prefix = _slicePrefixSpans(spans, charEnd);
    if (prefix.isEmpty || prefix.any((InlineSpan s) => s is! TextSpan)) {
      final String sub = _spansPlainText(spans);
      final int clamped = charEnd.clamp(0, sub.length);
      final TextPainter p = TextPainter(
        text: TextSpan(
          text: sub.substring(0, clamped),
          style: defaultStyle.merge(AppType.monoCode),
        ),
        textDirection: dir,
        textScaler: scaler,
      )..layout();
      final double w = p.width;
      p.dispose();
      return w;
    }
    final TextPainter p = TextPainter(
      text: TextSpan(style: defaultStyle, children: prefix),
      textDirection: dir,
      textScaler: scaler,
    )..layout();
    final double w = p.width;
    p.dispose();
    return w;
  }
}

String _spansPlainText(List<InlineSpan> spans) {
  final StringBuffer out = StringBuffer();
  void walk(List<InlineSpan> list) {
    for (final InlineSpan span in list) {
      if (span is TextSpan) {
        if (span.text != null) out.write(span.text);
        if (span.children != null) walk(span.children!);
      } else {
        out.write('\uFFFC');
      }
    }
  }

  walk(spans);
  return out.toString();
}

List<InlineSpan> _slicePrefixSpans(List<InlineSpan> spans, int remaining) {
  final List<InlineSpan> out = <InlineSpan>[];
  int left = remaining;
  void walk(List<InlineSpan> list, TextStyle? parentStyle) {
    for (final InlineSpan span in list) {
      if (left <= 0) return;
      if (span is TextSpan) {
        final TextStyle? effective =
            parentStyle == null ? span.style : parentStyle.merge(span.style);
        final String? t = span.text;
        if (t != null && t.isNotEmpty) {
          if (t.length <= left) {
            out.add(TextSpan(text: t, style: effective));
            left -= t.length;
          } else {
            out.add(TextSpan(text: t.substring(0, left), style: effective));
            left = 0;
            return;
          }
        }
        if (span.children != null) walk(span.children!, effective);
      } else {
        out.add(span);
        left -= 1;
      }
    }
  }

  walk(spans, null);
  return out;
}

List<InlineSpan> _highlightLineSpans(
  List<InlineSpan> spans, {
  required List<(int, CodeSearchMatch)> matches,
  required int activeGlobalIndex,
  required AppColors colors,
}) {
  final List<InlineSpan> out = <InlineSpan>[];
  int cursor = 0;

  void emitSlice(String text, TextStyle? style, int startOffset) {
    int pos = 0;
    for (final (int globalIdx, CodeSearchMatch m) in matches) {
      final int relStart = m.start - startOffset;
      final int relEnd = m.end - startOffset;
      if (relEnd <= pos || relStart >= text.length) continue;
      if (relStart > pos) {
        out.add(TextSpan(text: text.substring(pos, relStart), style: style));
      }
      final int sliceStart = math.max(pos, relStart);
      final int sliceEnd = math.min(text.length, relEnd);
      final bool isActive = globalIdx == activeGlobalIndex;
      out.add(
        TextSpan(
          text: text.substring(sliceStart, sliceEnd),
          style: (style ?? const TextStyle()).copyWith(
            color: isActive ? colors.onPrimary : colors.onPrimaryContainer,
            backgroundColor:
                isActive ? colors.primary : colors.primaryContainer,
          ),
        ),
      );
      pos = sliceEnd;
    }
    if (pos < text.length) {
      out.add(TextSpan(text: text.substring(pos), style: style));
    }
  }

  void walk(List<InlineSpan> list, TextStyle? parentStyle) {
    for (final InlineSpan span in list) {
      if (span is TextSpan) {
        final TextStyle? effective =
            parentStyle == null ? span.style : parentStyle.merge(span.style);
        final String? t = span.text;
        if (t != null && t.isNotEmpty) {
          emitSlice(t, effective, cursor);
          cursor += t.length;
        }
        if (span.children != null) walk(span.children!, effective);
      } else {
        out.add(span);
        cursor += 1;
      }
    }
  }

  walk(spans, null);
  return out;
}

class _ObserveWidth extends SingleChildRenderObjectWidget {
  const _ObserveWidth({required this.onWidth, super.child});

  final ValueChanged<double> onWidth;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderObserveWidth(onWidth);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderObserveWidth renderObject,
  ) {
    renderObject.onWidth = onWidth;
  }
}

class _RenderObserveWidth extends RenderProxyBox {
  _RenderObserveWidth(this.onWidth);

  ValueChanged<double> onWidth;

  @override
  void performLayout() {
    super.performLayout();
    final double w = child?.size.width ?? 0;
    if (w > 0) onWidth(w);
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.line,
    required this.wrap,
    this.offsetX = 0,
    this.height,
    this.lineMatches,
    this.activeMatchGlobalIndex = -1,
    this.onWidthMeasured,
    this.onHorizontalDragStart,
    this.onHorizontalDrag,
    this.onHorizontalDragEnd,
    this.onToggleFold,
    super.key,
  });

  final CodeLine line;
  final bool wrap;

  /// Shared with every other line, so the block moves as one.
  final double offsetX;

  /// The measured height of one line, which a sideways line needs because it
  /// sizes itself to what it is given rather than to its text.
  final double? height;
  final List<(int, CodeSearchMatch)>? lineMatches;
  final int activeMatchGlobalIndex;
  final ValueChanged<double>? onWidthMeasured;
  final ValueChanged<DragStartDetails>? onHorizontalDragStart;
  final ValueChanged<DragUpdateDetails>? onHorizontalDrag;
  final ValueChanged<DragEndDetails>? onHorizontalDragEnd;
  final void Function(String path)? onToggleFold;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final bool canFold = line.foldPath != null && onToggleFold != null;
    final List<InlineSpan> spans =
        lineMatches == null || lineMatches!.isEmpty
        ? line.spans
        : _highlightLineSpans(
            line.spans,
            matches: lineMatches!,
            activeGlobalIndex: activeMatchGlobalIndex,
            colors: c,
          );
    // 32dp for the number, 20dp for the fold caret: the board's own gutter.
    final Widget gutter = Row(
      children: <Widget>[
        SizedBox(
          width: 32,
          child: Text(
            '${line.number}',
            textAlign: TextAlign.right,
            style: AppType.monoCode.copyWith(color: c.onSurfaceMuted),
          ),
        ),
        SizedBox(
          width: 20,
          child: canFold
              ? Icon(
                  line.folded
                      ? Icons.chevron_right_rounded
                      : Icons.expand_more_rounded,
                  size: 16,
                  color: c.iconMuted,
                )
              : null,
        ),
      ],
    );

    final Widget rich = Text.rich(
      TextSpan(children: spans),
      softWrap: wrap,
      overflow: TextOverflow.clip,
    );
    final Widget text = onWidthMeasured != null && !wrap
        ? _ObserveWidth(onWidth: onWidthMeasured!, child: rich)
        : rich;

    Widget row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        gutter,
        Expanded(
          child: wrap
              ? text
              : ClipRect(
                  child: Transform.translate(
                    offset: Offset(-offsetX, 0),
                    child: OverflowBox(
                      alignment: Alignment.centerLeft,
                      maxWidth: double.infinity,
                      child: text,
                    ),
                  ),
                ),
        ),
      ],
    );
    if (!wrap && height != null) {
      row = SizedBox(height: height, child: row);
    }

    final Widget body = canFold
        ? InkWell(
            enableFeedback: false,
            onTap: () => onToggleFold!(line.foldPath!),
            child: row,
          )
        : row;
    if (onHorizontalDrag == null) return body;
    // The drag is on every line, so wherever the finger lands the whole block
    // moves; the vertical gesture still belongs to the list above.
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: onHorizontalDragStart,
      onHorizontalDragUpdate: onHorizontalDrag,
      onHorizontalDragEnd: onHorizontalDragEnd,
      onHorizontalDragCancel: () => onHorizontalDragEnd?.call(DragEndDetails()),
      child: body,
    );
  }
}

/// A short, non-scrolling code block: the export sheet's snippet, a doc's
/// example request or response.
class CodeBlock extends StatelessWidget {
  const CodeBlock({
    required this.source,
    this.env,
    this.onSurface = false,
    this.showLineNumbers = false,
    this.compact = false,
    this.maxHeight,
    super.key,
  });

  final String source;
  final Environment? env;

  /// True inside a sheet, where the sheet already owns `surfaceContainer`.
  final bool onSurface;
  final bool showLineNumbers;
  final bool compact;

  /// Caps the block and lets the code scroll inside it, both ways.
  ///
  /// The block owns the scrolling so that its outline stays where it is.
  /// Scrolling the whole block instead took the outline with it, and a
  /// snippet wider than the sheet then looked like it had no boundary at all.
  final double? maxHeight;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final TextStyle base = AppType.monoCode;
    final JsonOutline outline = JsonOutline.of(
      source,
      colors: c,
      base: base,
      env: env,
      compact: compact,
    );
    final bool scrolls = maxHeight != null;
    final Widget lines = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final CodeLine line in outline.lines)
          Row(
            mainAxisSize: scrolls ? MainAxisSize.min : MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (showLineNumbers) ...<Widget>[
                SizedBox(
                  width: 28,
                  child: Text(
                    '${line.number}',
                    textAlign: TextAlign.right,
                    style: base.copyWith(color: c.onSurfaceMuted),
                  ),
                ),
                const SizedBox(width: Space.md),
              ],
              // Unbounded inside the horizontal scroll, so the line takes the
              // width it needs rather than the width it is given.
              if (scrolls)
                Text.rich(TextSpan(children: line.spans), softWrap: false)
              else
                Expanded(child: Text.rich(TextSpan(children: line.spans))),
            ],
          ),
      ],
    );

    return Container(
      width: scrolls ? null : double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: Space.lg,
        vertical: Space.md,
      ),
      decoration: BoxDecoration(
        color: onSurface ? c.surface : c.surfaceContainer,
        borderRadius: Radii.cardR,
        border: Border.all(color: c.outline),
      ),
      child: scrolls
          ? ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight!),
              child: SingleChildScrollView(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: lines,
                ),
              ),
            )
          : lines,
    );
  }
}

/// Copies [text] and says so.
Future<void> copyToClipboard(String text) =>
    Clipboard.setData(ClipboardData(text: text));

/// What an outline was built from. Rebuilding it when none of this changed is
/// the difference between a smooth drag and a parse every frame.
class _OutlineKey {
  const _OutlineKey({
    required this.source,
    required this.raw,
    required this.folds,
    required this.colors,
    required this.env,
    required this.scaler,
    required this.defaultStyle,
  });

  final String source;
  final bool raw;
  final int folds;
  final AppColors colors;
  final Environment? env;
  final TextScaler scaler;
  final TextStyle defaultStyle;

  @override
  bool operator ==(Object other) =>
      other is _OutlineKey &&
      other.raw == raw &&
      other.folds == folds &&
      identical(other.colors, colors) &&
      identical(other.env, env) &&
      other.scaler == scaler &&
      other.defaultStyle == defaultStyle &&
      other.source == source;

  @override
  int get hashCode =>
      Object.hash(source, raw, folds, colors, env, scaler, defaultStyle);
}
