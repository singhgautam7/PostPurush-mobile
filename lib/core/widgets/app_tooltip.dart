import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// Styled inverse tooltip matching Kuber's tooltip tokens.
class AppTooltip extends StatelessWidget {
  const AppTooltip({
    required this.message,
    required this.child,
    this.preferBelow = false,
    super.key,
  });

  final String message;
  final Widget child;
  final bool preferBelow;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Tooltip(
      message: message,
      preferBelow: preferBelow,
      textStyle: AppType.label.copyWith(color: c.onInverseSurface),
      decoration: BoxDecoration(
        color: c.inverseSurface,
        borderRadius: const BorderRadius.all(Radius.circular(Radii.chip)),
      ),
      child: child,
    );
  }
}
