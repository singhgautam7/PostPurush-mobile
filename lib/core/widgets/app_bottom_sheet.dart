import 'package:flutter/material.dart';

import '../motion/motion.dart';
import '../theme/app_theme.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_button.dart';
import 'section_header.dart';

/// The one sheet shell: a 32x4 handle, 28dp top radius, the sheet's own
/// `surfaceContainer` fill, a scrollable body and optional pinned actions.
///
/// The fill matters: a sheet is `surfaceContainer`, so a card *inside* one is
/// `surface`. Every group in a sheet passes `onSurface: true` for that reason.
class AppBottomSheet extends StatelessWidget {
  const AppBottomSheet({
    required this.child,
    this.title,
    this.note,
    this.subtitle,
    this.actions,
    this.scrollable = true,
    this.expand = false,
    super.key,
  });

  final Widget child;
  final String? title;

  /// The mono count at the right of the title.
  final String? note;

  /// A mono line under the title.
  final String? subtitle;

  /// Pinned under the body, outside the scroll area.
  final Widget? actions;
  final bool scrollable;

  /// A tall sheet whose body is the only thing that scrolls.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final double height = MediaQuery.sizeOf(context).height;
    final Widget body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.screen),
      child: child,
    );

    return Container(
      constraints: expand
          ? BoxConstraints(minHeight: height * 0.9, maxHeight: height * 0.9)
          : BoxConstraints(maxHeight: height * 0.9),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: Radii.sheetR,
        border: Border(
          top: BorderSide(color: c.outline),
          left: BorderSide(color: c.outline),
          right: BorderSide(color: c.outline),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const SizedBox(height: Space.row),
            Center(
              child: Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: c.onSurfaceVariant,
                  borderRadius: Radii.fullR,
                ),
              ),
            ),
            if (title != null) ...<Widget>[
              const SizedBox(height: Space.lg),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.screen),
                child: SheetTitle(
                  title: title!,
                  note: note,
                  subtitle: subtitle,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Flexible(
              fit: expand ? FlexFit.tight : FlexFit.loose,
              child: scrollable ? SingleChildScrollView(child: body) : body,
            ),
            if (actions != null) ...<Widget>[
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.screen),
                child: actions!,
              ),
            ],
            const SizedBox(height: Space.xxl),
          ],
        ),
      ),
    );
  }
}

/// Opens [builder] in the shared shell. Everything that presents a sheet goes
/// through here so none of them drift apart.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  String? title,
  String? note,
  String? subtitle,
  Widget? actions,
  bool expand = false,
  bool scrollable = true,
}) {
  final NavigatorState nav = Navigator.of(context, rootNavigator: true);
  final AppColors c = context.colors;
  return nav.push(
    _SheetRoute<T>(
      capturedThemes: InheritedTheme.capture(from: context, to: nav.context),
      barrierLabel: MaterialLocalizations.of(context).scrimLabel,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      modalBarrierColor: c.scrim,
      sheetAnimationStyle: appSheetStyle(context),
      builder: (BuildContext context) => RepaintBoundary(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: AppBottomSheet(
            title: title,
            note: note,
            subtitle: subtitle,
            actions: actions,
            expand: expand,
            scrollable: scrollable,
            child: Builder(builder: builder),
          ),
        ),
      ),
    ),
  );
}

/// Pauses the push slide clock until frame 1 finishes laying out, so heavy
/// sheets never lose their slide frames during initial build.
class _SheetRoute<T> extends ModalBottomSheetRoute<T> {
  _SheetRoute({
    required super.builder,
    required super.isScrollControlled,
    super.capturedThemes,
    super.barrierLabel,
    super.backgroundColor,
    super.modalBarrierColor,
    super.sheetAnimationStyle,
  });

  @override
  TickerFuture didPush() {
    final TickerFuture future = super.didPush();
    if (controller case final AnimationController c when c.isAnimating) {
      c.stop();
      WidgetsBinding.instance.endOfFrame.then((_) {
        if (isActive &&
            !c.isAnimating &&
            c.value == 0 &&
            c.status == AnimationStatus.forward) {
          c.forward();
        }
      });
    }
    return future;
  }
}

/// A confirmation that names what will be lost. Returns true on confirm.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
}) async {
  final AppColors c = context.colors;
  final bool? ok = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    animationStyle: appDialogStyle(context),
    barrierColor: c.scrim,
    builder: (BuildContext ctx) => Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.sheet),
        side: BorderSide(color: c.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.md,
          children: <Widget>[
            Text(title, style: AppType.sheetTitle.copyWith(color: c.onSurface)),
            Text(
              message,
              style: AppType.body.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: Space.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: Space.sm,
              children: <Widget>[
                AppButton(
                  label: cancelLabel,
                  compact: true,
                  type: AppButtonType.secondary,
                  onPressed: () => Navigator.of(ctx).pop(false),
                ),
                AppButton(
                  label: confirmLabel,
                  compact: true,
                  type: AppButtonType.danger,
                  onPressed: () => Navigator.of(ctx).pop(true),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return ok ?? false;
}

/// A three-way question: Save, Discard or Cancel, which is what closing an
/// unsaved request asks.
enum SaveChoice { save, discard, cancel }

Future<SaveChoice> askToSave(
  BuildContext context, {
  required String name,
}) async {
  final AppColors c = context.colors;
  final SaveChoice? choice = await showDialog<SaveChoice>(
    context: context,
    useRootNavigator: true,
    animationStyle: appDialogStyle(context),
    barrierColor: c.scrim,
    builder: (BuildContext ctx) => Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.sheet),
        side: BorderSide(color: c.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.md,
          children: <Widget>[
            Text(
              'Save $name?',
              style: AppType.sheetTitle.copyWith(color: c.onSurface),
            ),
            Text(
              'It has edits that are not saved yet.',
              style: AppType.body.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: Space.sm),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: <Widget>[
                AppButton(
                  label: 'Cancel',
                  compact: true,
                  type: AppButtonType.secondary,
                  onPressed: () => Navigator.of(ctx).pop(SaveChoice.cancel),
                ),
                AppButton(
                  label: 'Discard',
                  compact: true,
                  type: AppButtonType.danger,
                  onPressed: () => Navigator.of(ctx).pop(SaveChoice.discard),
                ),
                AppButton(
                  label: 'Save',
                  compact: true,
                  onPressed: () => Navigator.of(ctx).pop(SaveChoice.save),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return choice ?? SaveChoice.cancel;
}
