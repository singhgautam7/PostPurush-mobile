import 'package:flutter/material.dart';

import '../motion/motion_level.dart';
import '../motion/spring_curve.dart';

/// Spacing constants for all screens and sheets. Single source of truth for
/// visual rhythm.
abstract final class Space {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Horizontal screen margin.
  static const double screen = 20;

  /// Vertical padding inside a dense key/value or history row.
  static const double row = 10;

  /// Gap between titled sections.
  static const double section = 20;

  /// Bottom scroll padding so the last row clears the floating nav pill.
  static const double bottomSafe = 108;

  /// Bottom scroll padding on the workspace, which carries the collapsed
  /// response dock as well as the nav pill.
  static const double bottomSafeDock = 196;
}

/// Corner radii.
abstract final class Radii {
  static const double chip = 8;
  static const double squircle = 12;
  static const double thumb = 14;
  static const double card = 20;
  static const double sheet = 28;
  static const double full = 999;

  static const BorderRadius chipR = BorderRadius.all(Radius.circular(chip));
  static const BorderRadius squircleR = BorderRadius.all(
    Radius.circular(squircle),
  );
  static const BorderRadius thumbR = BorderRadius.all(Radius.circular(thumb));
  static const BorderRadius cardR = BorderRadius.all(Radius.circular(card));
  static const BorderRadius dockR = BorderRadius.all(Radius.circular(sheet));
  static const BorderRadius sheetR = BorderRadius.vertical(
    top: Radius.circular(sheet),
  );
  static const BorderRadius fullR = BorderRadius.all(Radius.circular(full));
}

/// Icon sizing and tap target rules.
abstract final class IconSpec {
  static const double size = 24;
  static const double small = 20;
  static const double tiny = 18;

  /// 40dp glyph button disc centred inside a 48dp hit target.
  static const double button = 40;

  /// Nav pill item hit width/height.
  static const double navTarget = 44;
  static const double tapTarget = 48;
}

/// Motion timings, springs, and level resolution matching the Kuber kit.
abstract final class Motion {
  // ---- Effects (opacity, colour: never springs) ----
  static const Duration instant = Duration(milliseconds: 90);
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration navIndicator = Duration(milliseconds: 220);
  static const Duration containerTransform = Duration(milliseconds: 240);
  static const Duration lensSwap = Duration(milliseconds: 240);
  static const Duration sheet = Duration(milliseconds: 260);
  static const Duration navHide = Duration(milliseconds: 160);
  static const Duration snackEnter = Duration(milliseconds: 180);
  static const Duration snackExit = Duration(milliseconds: 140);
  static const Duration reducedFade = Duration(milliseconds: 90);
  static const Duration reducedSpring = Duration(milliseconds: 120);
  static const Duration fxInstant = instant;
  static const Duration fxFast = fast;
  static const Duration fxDefault = Duration(milliseconds: 200);
  static const Duration reflow = Duration(milliseconds: 230);
  static const Duration digitRoll = Duration(milliseconds: 300);

  /// Delay before switching from send hairline to response dock motion.
  static const Duration sendHairline = Duration(milliseconds: 120);

  /// Minimum wait before showing a skeleton / loader (`250 ms`).
  static const Duration loadingThreshold = Duration(milliseconds: 250);

  // ---- Curves ----
  static const Curve curveEffects = Cubic(0.33, 1, 0.68, 1);
  static const Curve spring = Curves.easeOutBack;
  static const Curve decelerate = curveEffects;
  static const Curve standard = Curves.easeInOut;

  // ---- Springs (mass 1, retargeted via SpringTo) ----
  static final SpringDescription springFast =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 800, ratio: 0.6);
  static final SpringDescription springDefault =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 380, ratio: 0.8);
  static final SpringDescription springSlow =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 200, ratio: 0.8);
  static final SpringDescription springStandard =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 700, ratio: 0.9);
  static final SpringDescription springSubtle =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 600, ratio: 1.0);

  static final SpringCurve fastCurve = SpringCurve(springFast);
  static final SpringCurve defaultCurve = SpringCurve(springDefault);
  static final SpringCurve slowCurve = SpringCurve(springSlow);
  static final SpringCurve standardCurve = SpringCurve(springStandard);
  static final SpringCurve subtleCurve = SpringCurve(springSubtle);

  static SpringDescription spatial(
    MotionLevel level,
    SpringDescription expressive,
  ) => level == MotionLevel.subtle ? springSubtle : expressive;

  static SpringCurve spatialCurve(MotionLevel level, SpringCurve expressive) =>
      level == MotionLevel.subtle ? subtleCurve : expressive;

  // ---- Stagger ----
  static const Duration staggerStep = Duration(milliseconds: 30);
  static const int staggerLimit = 6;

  static Duration staggerDelay(int index) =>
      staggerStep *
      (index < 0 ? 0 : (index < staggerLimit ? index : staggerLimit - 1));

  // ---- Theme Reveal ----
  static const Duration themeReveal = Duration(milliseconds: 800);
  static const Duration themeRevealSubtle = Duration(milliseconds: 500);
  static const Curve themeRevealCurve = Curves.easeInOutSine;
  static const Curve themeRevealSubtleCurve = Curves.easeInOutSine;

  // ---- Press amounts ----
  static const double pressScaleCard = 0.98;
  static const double pressScaleSubtle = 0.99;
  static const double pressScaleFab = 0.96;
  static const double pressScaleChip = 0.96;
  static const double buttonGroupWiden = 0.15;

  /// Effective motion tier: automatic hardware RAM tier (`expressive` /
  /// `subtle`), overridden to `off` when Android's "Remove animations" or
  /// accessible navigation is enabled.
  static MotionLevel levelOf(BuildContext context) {
    final MotionScope? scope = MotionScope.maybeOf(context);
    if (scope != null) return scope.level;
    final bool sysOff =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        (MediaQuery.maybeAccessibleNavigationOf(context) ?? false);
    return sysOff ? MotionLevel.off : MotionLevel.expressive;
  }

  /// True whenever motion is not Expressive (`Subtle` or `Off`).
  static bool reduced(BuildContext context) =>
      levelOf(context) != MotionLevel.expressive;

  /// Duration matching [levelOf]: Off uses [reducedFade], Expressive/Subtle use [full].
  static Duration of(BuildContext context, Duration full) =>
      levelOf(context) == MotionLevel.off ? reducedFade : full;

  static Curve curveOf(BuildContext context, Curve full) =>
      levelOf(context) == MotionLevel.off ? Curves.linear : full;

  /// Sets variable `'wght'` variation alongside standard [FontWeight] mapping.
  static TextStyle weightStyle(TextStyle base, double wght) => base.copyWith(
    fontWeight: FontWeight.lerp(
      FontWeight.w100,
      FontWeight.w900,
      ((wght - 100) / 800).clamp(0.0, 1.0),
    ),
    fontVariations: <FontVariation>[FontVariation('wght', wght)],
  );
}

abstract final class Elevations {
  static const double navPill = 6;
  static const double navPillBlur = 18;
}

/// Floating bottom nav pill geometry.
abstract final class NavSpec {
  static const double height = 60;
  static const double inset = 28;
  static const double bottom = 24;
  static const double item = 44;
  static const double padding = 8;

  /// Gap between selected pill edge and neighbor items.
  static const double gap = 2;

  /// Off-screen distance used when hiding the bar while scrolling.
  static const double hideTravel = 96;
}

/// Thresholds and geometry for the morphing floating header pill.
abstract final class HeaderThresholds {
  static const double pillOn = 32;
  static const double pillOff = 8;
  static const double hideAfter = 16;
  static const double showAfter = 8;
  static const Duration stopDelay = Duration(milliseconds: 300);
  static const double pillHeight = 56;
  static const double pillMargin = 12;
  static const double pillTop = 8;
  static const double pillRadius = 28;
}
