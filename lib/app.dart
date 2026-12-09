import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/motion/motion.dart';
import 'core/routing/router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/palette.dart';
import 'core/util/wallpaper_seed.dart';
import 'features/settings/settings_controller.dart';

/// Builds the [ThemeData] for one [brightness] from settings and wallpaper seed.
ThemeData themeFor(AppSettings s, Color? seed, Brightness brightness) {
  final Tone tone = s.toneFor(brightness);
  return !s.dynamicColor || seed == null
      ? AppTheme.of(s.family, tone, expressive: s.expressiveColors)
      : AppTheme.fromSeed(seed, tone, expressive: s.expressiveColors);
}

class PostPurushApp extends ConsumerStatefulWidget {
  const PostPurushApp({super.key});

  @override
  ConsumerState<PostPurushApp> createState() => _PostPurushAppState();
}

class _PostPurushAppState extends ConsumerState<PostPurushApp> {
  // Read once: the flow is shown on the first launch and the flag is written
  // on the way out, so re-reading it would rebuild the router mid-session.
  late final GoRouter _router = buildRouter(
    onboarded: ref.read(settingsProvider).onboarded,
  );

  @override
  Widget build(BuildContext context) {
    final AppSettings settings = ref.watch(settingsProvider);
    ref.watch(hapticsEnabledProvider);
    final Color? seed = settings.dynamicColor
        ? ref.watch(wallpaperSeedProvider).value
        : null;

    return MaterialApp.router(
      title: 'PostPurush',
      debugShowCheckedModeBanner: false,
      themeMode: settings.themeMode,
      themeAnimationDuration: Duration.zero,
      theme: themeFor(settings, seed, Brightness.light),
      darkTheme: themeFor(settings, seed, Brightness.dark),
      routerConfig: _router,
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        final MediaQueryData scaled = settings.textScale == 1.0
            ? mq
            : mq.copyWith(
                textScaler: TextScaler.linear(
                  (mq.textScaler.scale(1.0) * settings.textScale).clamp(
                    0.75,
                    2.0,
                  ),
                ),
              );
        return MediaQuery(
          data: scaled,
          child: MotionScopeHost(
            child: NotificationListener<ScrollNotification>(
              onNotification: (ScrollNotification n) {
                if (n is ScrollStartNotification ||
                    n is ScrollUpdateNotification) {
                  AppHaptics.scrolling = true;
                } else if (n is ScrollEndNotification) {
                  AppHaptics.scrolling = false;
                }
                return false;
              },
              child: ThemeRipple(
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
    );
  }
}
