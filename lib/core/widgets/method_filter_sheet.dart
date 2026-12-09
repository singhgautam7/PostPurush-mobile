import 'package:flutter/material.dart';

import '../models/http_method.dart';
import '../motion/motion.dart';
import '../theme/app_theme.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_bottom_sheet.dart';
import 'app_button.dart';
import 'chips.dart';

/// Shared HTTP method multi-select filter bottom sheet (Explore & History).
///
/// By default every method in [HttpMethod.values] is selected. Passing an
/// empty or full set treats all methods as active.
Future<Set<HttpMethod>?> showMethodFilterSheet(
  BuildContext context, {
  required Set<HttpMethod> selected,
}) {
  final Set<HttpMethod> initial = selected.isEmpty
      ? Set<HttpMethod>.from(HttpMethod.values)
      : Set<HttpMethod>.from(selected);
  return showAppSheet<Set<HttpMethod>>(
    context: context,
    title: 'HTTP method',
    subtitle: 'All methods are included by default.',
    builder: (BuildContext sheetContext) =>
        _MethodFilterSheetBody(initial: initial),
  );
}

/// Shared trigger chip placed at the end of quick filter rows.
class MethodFilterChip extends StatelessWidget {
  const MethodFilterChip({
    required this.selectedMethods,
    required this.onTap,
    super.key,
  });

  final Set<HttpMethod> selectedMethods;
  final VoidCallback onTap;

  bool get isFiltered =>
      selectedMethods.isNotEmpty &&
      selectedMethods.length < HttpMethod.values.length;

  String get label {
    if (!isFiltered) return 'HTTP Method';
    if (selectedMethods.length == 1) return selectedMethods.first.label;
    return 'Method (${selectedMethods.length})';
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return PillChip(
      label: label,
      selected: isFiltered,
      showCheck: false,
      trailing: Icon(
        Icons.keyboard_arrow_down_rounded,
        size: 18,
        color: isFiltered ? c.onPrimaryContainer : c.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}

class _MethodFilterSheetBody extends StatefulWidget {
  const _MethodFilterSheetBody({required this.initial});

  final Set<HttpMethod> initial;

  @override
  State<_MethodFilterSheetBody> createState() => _MethodFilterSheetBodyState();
}

class _MethodFilterSheetBodyState extends State<_MethodFilterSheetBody> {
  late Set<HttpMethod> _selected = Set<HttpMethod>.from(widget.initial);

  bool get _allSelected => _selected.length == HttpMethod.values.length;

  void _toggle(HttpMethod m) {
    AppHaptics.tick();
    setState(() {
      if (_selected.contains(m)) {
        if (_selected.length > 1) _selected.remove(m);
      } else {
        _selected.add(m);
      }
    });
  }

  void _toggleAll() {
    AppHaptics.tick();
    setState(() {
      if (_allSelected) {
        _selected = <HttpMethod>{HttpMethod.get};
      } else {
        _selected = Set<HttpMethod>.from(HttpMethod.values);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: Space.lg,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              _allSelected
                  ? 'All ${HttpMethod.values.length} selected'
                  : '${_selected.length} of ${HttpMethod.values.length} selected',
              style: AppType.monoLabel.copyWith(color: c.onSurfaceVariant),
            ),
            AppButton(
              label: _allSelected ? 'Only GET' : 'Select all',
              compact: true,
              type: AppButtonType.text,
              padding: const EdgeInsets.symmetric(horizontal: Space.xs),
              onPressed: _toggleAll,
            ),
          ],
        ),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: <Widget>[
            for (final HttpMethod m in HttpMethod.values)
              _MethodToggleTile(
                method: m,
                selected: _selected.contains(m),
                onTap: () => _toggle(m),
              ),
          ],
        ),
        Row(
          spacing: Space.row,
          children: <Widget>[
            Expanded(
              child: AppButton(
                label: 'Reset',
                type: AppButtonType.outlined,
                fullWidth: true,
                onPressed: _allSelected
                    ? null
                    : () => setState(
                        () => _selected = Set<HttpMethod>.from(HttpMethod.values),
                      ),
              ),
            ),
            Expanded(
              flex: 2,
              child: AppButton(
                label: 'Apply',
                icon: Icons.check_rounded,
                fullWidth: true,
                onPressed: () => Navigator.of(context).pop(_selected),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Kuber-style toggle pill button for each HTTP method.
class _MethodToggleTile extends StatelessWidget {
  const _MethodToggleTile({
    required this.method,
    required this.selected,
    required this.onTap,
  });

  final HttpMethod method;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final MotionLevel level = Motion.levelOf(context);
    final bool off = level == MotionLevel.off;
    final Color bg = selected ? c.primaryContainer : c.surface;
    final Color fg = selected ? c.onPrimaryContainer : c.onSurfaceVariant;
    final Color border = selected ? c.primary : c.outline;

    return Pressable(
      kind: PressKind.chip,
      morphCorners: false,
      haptic: false,
      child: AnimatedContainer(
        duration: off ? Motion.fxInstant : Motion.fxFast,
        curve: Motion.curveEffects,
        constraints: const BoxConstraints(minHeight: 40),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(selected ? 12 : 10),
          border: Border.all(color: border),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(selected ? 12 : 10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            enableFeedback: false,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: Space.sm,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: <Widget>[
                  Icon(
                    selected
                        ? Icons.check_rounded
                        : Icons.add_rounded,
                    size: 16,
                    color: fg,
                  ),
                  Text(
                    method.label,
                    style: AppType.monoLabelStrong.copyWith(color: fg),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
