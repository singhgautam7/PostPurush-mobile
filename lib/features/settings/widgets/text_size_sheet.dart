import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/motion/motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/palette.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/cards.dart';
import '../settings_controller.dart';

/// Human label for a 1..5 text size level (3 is the default 100%).
String textSizeLabel(int level) => switch (level.clamp(1, 5)) {
  1 => 'Small',
  2 => 'Compact',
  3 => 'Default',
  4 => 'Large',
  _ => 'Extra large',
};

/// Live 5-step text scale sheet matching Kuber's `TextSizeSheet`.
class TextSizeSheet extends ConsumerStatefulWidget {
  const TextSizeSheet({super.key});

  static Future<void> show(BuildContext context) => showAppSheet<void>(
    context: context,
    title: 'Text size',
    subtitle: 'LOOK',
    actions: AppButton(
      label: 'Done',
      fullWidth: true,
      onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
    ),
    builder: (_) => const TextSizeSheet(),
  );

  @override
  ConsumerState<TextSizeSheet> createState() => _TextSizeSheetState();
}

class _TextSizeSheetState extends ConsumerState<TextSizeSheet> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final int currentLevel = ref.watch(
      settingsProvider.select((AppSettings s) => s.textSizeLevel),
    );
    final double sliderValue =
        (_dragValue ?? currentLevel.toDouble()).clamp(1.0, 5.0);
    final int activeLevel = sliderValue.round().clamp(1, 5);
    final String activeLabel = textSizeLabel(activeLevel);
    final double activeScale = AppSettings.textSizeScales[activeLevel - 1];
    final int percentage = (activeScale * 100).round();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              'Scale',
              style: AppType.titleMedium.copyWith(color: c.onSurface),
            ),
            Text(
              '$activeLabel ($percentage%)',
              style: AppType.monoLabelStrong.copyWith(color: c.primary),
            ),
          ],
        ),
        const SizedBox(height: Space.sm),
        SliderTheme(
          data: SliderThemeData(
            activeTrackColor: c.primary,
            inactiveTrackColor: c.surfaceContainerHigh,
            thumbColor: c.primary,
            padding: EdgeInsets.zero,
          ),
          child: Slider(
            // ignore: deprecated_member_use
            year2023: false,
            value: sliderValue,
            min: 1.0,
            max: 5.0,
            divisions: 4,
            label: '$activeLabel ($percentage%)',
            onChanged: (double v) {
              setState(() => _dragValue = v);
              final int next = v.round();
              if (next != currentLevel) {
                AppHaptics.tick();
                ref.read(settingsProvider.notifier).setTextSizeLevel(next);
              }
            },
            onChangeEnd: (_) => setState(() => _dragValue = null),
          ),
        ),
        const SizedBox(height: Space.xs),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              'A',
              style: AppType.bodySmall.copyWith(
                fontSize: 12,
                color: c.onSurfaceVariant,
              ),
            ),
            Text(
              'Default',
              style: AppType.bodySmall.copyWith(
                color: activeLevel == 3 ? c.primary : c.onSurfaceVariant,
                fontWeight: activeLevel == 3
                    ? FontWeight.w600
                    : FontWeight.normal,
              ),
            ),
            Text(
              'A',
              style: AppType.titleMedium.copyWith(
                fontSize: 22,
                color: c.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        RowGroup(
          onSurface: true,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.sm,
                children: <Widget>[
                  Text(
                    'PREVIEW',
                    style: AppType.sectionHeader.copyWith(
                      color: c.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    'Every label, URL, and JSON value scales immediately across '
                    'screens and sheets.',
                    style: AppType.bodyMedium.copyWith(color: c.onSurface),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    spacing: Space.md,
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          '/v2/orders/status',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.monoTabular.copyWith(
                            color: c.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '200 · 118 ms',
                        style: AppType.monoLabel.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
