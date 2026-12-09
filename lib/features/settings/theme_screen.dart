import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/http_method.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/util/wallpaper_seed.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/chips.dart';
import '../../core/widgets/section_header.dart';
import 'settings_controller.dart';

/// More -> Settings -> Theme: Light / Dark / System, Expressive colours,
/// Pure black (across all 20 families when Dark or System), 2-column family
/// grid, Wallpaper dynamic colour, and live Preview card with ThemeRipple.
class ThemeScreen extends ConsumerStatefulWidget {
  const ThemeScreen({super.key});

  @override
  ConsumerState<ThemeScreen> createState() => _ThemeScreenState();
}

class _ThemeScreenState extends ConsumerState<ThemeScreen> {
  // Stored in state so intermediate rebuilds between pointer down and tap do
  // not reset the ThemeRipple origin (Part C1).
  Offset _down = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final AppSettings s = ref.watch(settingsProvider);
    final SettingsController controller = ref.read(settingsProvider.notifier);
    final Color? seed = ref.watch(wallpaperSeedProvider).value;
    final bool wallpaperAvailable = seed != null;
    final Tone previewTone = s.toneFor(MediaQuery.platformBrightnessOf(context));
    final bool isLightMode = s.themeMode == ThemeMode.light;

    void change(FutureOr<void> Function() apply) =>
        ThemeRipple.of(context).run(_down, apply);

    Widget optionCard({
      required Widget leading,
      required String title,
      required String subtitle,
      required bool value,
      required ValueChanged<bool>? onChanged,
      bool highlighted = false,
      bool enabled = true,
    }) => Material(
      color: c.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: Radii.cardR,
        side: BorderSide(
          color: highlighted ? c.primary : c.outline,
          width: highlighted ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        enableFeedback: false,
        borderRadius: Radii.cardR,
        overlayColor: rowPressedLayer(c),
        onTap: enabled && onChanged != null
            ? () {
                AppHaptics.tick();
                onChanged(!value);
              }
            : null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: AnimatedOpacity(
            opacity: enabled ? 1 : 0.38,
            duration: Motion.of(context, Motion.fast),
            child: Row(
              spacing: Space.md,
              children: <Widget>[
                leading,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        style: AppType.titleMedium.copyWith(color: c.onSurface),
                      ),
                      Text(
                        subtitle,
                        style: AppType.bodySmall.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: value,
                  onChanged: enabled && onChanged != null
                      ? (bool v) {
                          AppHaptics.tick();
                          onChanged(v);
                        }
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final ThemeFamily activeFamily =
        s.dynamicColor && seed != null ? ThemeFamily.fromSeed(seed) : s.family;

    return Scaffold(
      backgroundColor: c.surface,
      body: HeaderPage(
        header: AppHeader(title: 'Theme', onBack: () => context.pop()),
        body: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (PointerDownEvent e) => _down = e.position,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              Space.screen,
              0,
              Space.screen,
              Space.bottomSafe + MediaQuery.paddingOf(context).bottom,
            ),
            children: <Widget>[
              HeaderPage.gap(),
              const SizedBox(height: Space.sm),
              SegmentedToggle<ThemeMode>(
                options: const <(ThemeMode, String)>[
                  (ThemeMode.light, 'Light'),
                  (ThemeMode.dark, 'Dark'),
                  (ThemeMode.system, 'System'),
                ],
                selected: s.themeMode,
                showCheck: false,
                onChanged: (ThemeMode mode) =>
                    change(() => controller.setThemeMode(mode)),
              ),
              const SizedBox(height: Space.md),
              optionCard(
                leading: Container(
                  width: 40,
                  height: 40,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.outline),
                  ),
                  child: Row(
                    children: <Widget>[
                      for (final bool expressive in const <bool>[true, false])
                        Expanded(
                          child: ColoredBox(
                            color: activeFamily
                                .colors(previewTone, expressive: expressive)
                                .surfaceContainerHigh,
                          ),
                        ),
                    ],
                  ),
                ),
                title: 'Expressive colours',
                subtitle: 'Tinted surfaces from your active palette',
                value: s.expressiveColors,
                onChanged: (bool v) =>
                    change(() => controller.setExpressiveColors(value: v)),
              ),
              const SizedBox(height: Space.md),
              Semantics(
                label: isLightMode
                    ? 'Pure black disabled in Light mode'
                    : null,
                excludeSemantics: isLightMode,
                child: optionCard(
                  enabled: !isLightMode,
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF000000),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: c.outlineStrong),
                    ),
                  ),
                  title: 'Pure black',
                  subtitle: 'OLED black background in dark mode',
                  value: s.trueBlack && !isLightMode,
                  onChanged: (bool v) =>
                      change(() => controller.setTrueBlack(value: v)),
                ),
              ),
              const SizedBox(height: Space.section),
              SectionHeader(
                label: 'Colour families',
                note: '${ThemeFamily.all.length} palettes',
              ),
              const SizedBox(height: Space.row),
              _TwoColumnGrid(
                children: <Widget>[
                  for (final ThemeFamily family in ThemeFamily.all)
                    _FamilyCard(
                      family: family,
                      preview: family.colors(
                        previewTone,
                        expressive: s.expressiveColors,
                      ),
                      selected: !(s.dynamicColor && wallpaperAvailable) &&
                          family.id == s.familyId,
                      onTap: () => change(() async {
                        await controller.setDynamicColor(value: false);
                        await controller.setFamily(family.id);
                      }),
                    ),
                ],
              ),
              const SizedBox(height: Space.lg),
              optionCard(
                highlighted: s.dynamicColor && wallpaperAvailable,
                enabled: wallpaperAvailable,
                leading: !wallpaperAvailable
                    ? const AppIconTile(
                        icon: Icons.wallpaper_rounded,
                        muted: true,
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: <Widget>[
                          _ThemeDot(
                            ThemeFamily.fromSeed(seed)
                                .colors(
                                  previewTone,
                                  expressive: s.expressiveColors,
                                )
                                .primary,
                            size: 24,
                          ),
                          _ThemeDot(
                            ThemeFamily.fromSeed(seed)
                                .colors(
                                  previewTone,
                                  expressive: s.expressiveColors,
                                )
                                .primaryContainer,
                            size: 24,
                          ),
                        ],
                      ),
                title: 'From your wallpaper',
                subtitle: wallpaperAvailable
                    ? 'Dynamic colour from your Android wallpaper'
                    : 'Android 12 or later required',
                value: s.dynamicColor && wallpaperAvailable,
                onChanged: wallpaperAvailable
                    ? (bool v) =>
                          change(() => controller.setDynamicColor(value: v))
                    : null,
              ),
              const SizedBox(height: Space.section),
              const SectionHeader(label: 'Preview'),
              const SizedBox(height: Space.row),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'SAMPLE REQUEST',
                      style: AppType.sectionHeader.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: Space.xs),
                    Row(
                      spacing: Space.sm,
                      children: <Widget>[
                        const MethodChip(HttpMethod.get),
                        Expanded(
                          child: Text(
                            '/v2/forecast?city=Bengaluru',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.monoTabular.copyWith(
                              color: c.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.xs),
                    Text(
                      '200 OK · 84 ms · 1.8 KB · OKLCh palette active',
                      style: AppType.monoLabel.copyWith(color: c.success),
                    ),
                    const SizedBox(height: Space.lg),
                    Wrap(
                      spacing: Space.sm,
                      runSpacing: Space.sm,
                      children: <Widget>[
                        AppButton(
                          label: 'Primary',
                          compact: true,
                          onPressed: () {},
                        ),
                        AppButton(
                          label: 'Secondary',
                          compact: true,
                          type: AppButtonType.secondary,
                          onPressed: () {},
                        ),
                        const StatusChip(status: 200, reasonPhrase: 'OK'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FamilyCard extends StatelessWidget {
  const _FamilyCard({
    required this.family,
    required this.preview,
    required this.selected,
    required this.onTap,
  });

  final ThemeFamily family;
  final AppColors preview;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Pressable(
      kind: PressKind.card,
      child: Material(
        color: selected ? c.primaryContainer : c.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.cardR,
          side: BorderSide(
            color: selected ? c.primary : c.outline,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          enableFeedback: false,
          borderRadius: Radii.cardR,
          overlayColor: rowPressedLayer(c),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.all(selected ? 13 : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              spacing: Space.md,
              children: <Widget>[
                Row(
                  spacing: 6,
                  children: <Widget>[
                    _ThemeDot(preview.primary, size: 24),
                    _ThemeDot(preview.primaryContainer, size: 20),
                    _ThemeDot(
                      preview.surfaceContainerHigh,
                      size: 16,
                      border: c.outline,
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: <Widget>[
                    Text(
                      family.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.titleMedium.copyWith(
                        color: selected ? c.onPrimaryContainer : c.onSurface,
                      ),
                    ),
                    Text(
                      family.blurb,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall.copyWith(
                        color: selected
                            ? c.onPrimaryContainer.withValues(alpha: 0.8)
                            : c.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeDot extends StatelessWidget {
  const _ThemeDot(this.color, {required this.size, this.border});

  final Color color;
  final double size;
  final Color? border;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: border == null ? null : Border.all(color: border!),
    ),
  );
}

class _TwoColumnGrid extends StatelessWidget {
  const _TwoColumnGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    spacing: Space.md,
    children: <Widget>[
      for (int i = 0; i < children.length; i += 2)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.md,
            children: <Widget>[
              Expanded(child: children[i]),
              Expanded(
                child: i + 1 < children.length
                    ? children[i + 1]
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
    ],
  );
}
