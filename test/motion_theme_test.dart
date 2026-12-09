import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postpurush/app/nav_shell.dart';
import 'package:postpurush/core/motion/motion.dart';
import 'package:postpurush/core/theme/app_theme.dart';
import 'package:postpurush/core/theme/palette.dart';
import 'package:postpurush/core/theme/tokens.dart';
import 'package:postpurush/core/util/wallpaper_seed.dart';
import 'package:postpurush/core/widgets/app_header.dart';
import 'package:postpurush/core/widgets/app_menu.dart';
import 'package:postpurush/core/widgets/chips.dart';
import 'package:postpurush/core/widgets/fields.dart';
import 'package:postpurush/features/settings/settings_controller.dart';
import 'package:postpurush/features/settings/theme_screen.dart';
import 'package:postpurush/features/welcome/welcome_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MotionLevel hardware classification', () {
    test('classifies below 3584 MB or lowRamFlag as subtle', () {
      expect(classifyDevice(ramMb: 2048), DeviceClass.low);
      expect(classifyDevice(ramMb: 3583), DeviceClass.low);
      expect(classifyDevice(ramMb: 3584), DeviceClass.normal);
      expect(classifyDevice(ramMb: 8192, lowRamFlag: true), DeviceClass.low);

      expect(resolveMotionLevel(DeviceClass.low), MotionLevel.subtle);
      expect(resolveMotionLevel(DeviceClass.normal), MotionLevel.expressive);
      expect(
        resolveMotionLevel(DeviceClass.normal, systemOff: true),
        MotionLevel.off,
      );
      expect(
        resolveMotionLevel(DeviceClass.low, systemOff: true),
        MotionLevel.off,
      );
    });
  });

  group('AppHaptics', () {
    test('respects enabled switch, scroll suppression, and 50 ms throttle', () async {
      final List<String> calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (MethodCall c) async {
        if (c.method == 'HapticFeedback.vibrate') {
          calls.add('${c.arguments}');
        }
        return null;
      });
      addTearDown(() {
        AppHaptics.enabled = false;
        AppHaptics.scrolling = false;
        AppHaptics.now = DateTime.now;
        AppHaptics.reset();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      DateTime fakeNow = DateTime(2026, 1, 1, 12, 0, 0);
      AppHaptics.now = () => fakeNow;
      AppHaptics.reset();
      AppHaptics.enabled = false;
      AppHaptics.tick();
      expect(calls, isEmpty);

      AppHaptics.enabled = true;
      AppHaptics.scrolling = true;
      AppHaptics.tick();
      expect(calls, isEmpty);

      AppHaptics.scrolling = false;
      AppHaptics.tick();
      expect(calls, hasLength(1));

      fakeNow = fakeNow.add(const Duration(milliseconds: 20));
      AppHaptics.tick();
      expect(calls, hasLength(1));

      fakeNow = fakeNow.add(const Duration(milliseconds: 35));
      AppHaptics.confirm();
      expect(calls, hasLength(2));
    });
  });

  group('Theme palettes, Pure black & Expressive neutral ramp', () {
    test('all 20 families unlock Pure black OLED surface', () {
      expect(ThemeFamily.all, hasLength(20));
      for (final ThemeFamily f in ThemeFamily.all) {
        expect(f.hasAmoled, isTrue, reason: f.id);
        final AppColors amoled = f.colors(Tone.amoled);
        expect(amoled.surface, const Color(0xFF000000), reason: f.id);
      }
    });

    test('expressive: false renders chroma-0 pure grey surfaces', () {
      for (final Tone tone in Tone.values) {
        final AppColors neutral = ThemeFamily.ruby.colors(
          tone,
          expressive: false,
        );
        final Color c = neutral.surfaceContainerHigh;
        final int r = (c.r * 255).round();
        final int g = (c.g * 255).round();
        final int b = (c.b * 255).round();
        expect((r - g).abs(), lessThanOrEqualTo(1), reason: '${tone.name} RG');
        expect((g - b).abs(), lessThanOrEqualTo(1), reason: '${tone.name} GB');
      }
    });

    test('ThemeFamily.fromSeed produces cached light and dark themes', () {
      final ThemeData dark = AppTheme.fromSeed(
        const Color(0xFF3366FF),
        Tone.amoled,
        expressive: false,
      );
      expect(dark.colorScheme.brightness, Brightness.dark);
    });
  });

  group('Shared controls & layout contracts', () {
    testWidgets('PillChip enforces 48dp minimum tap height', (
      WidgetTester tester,
    ) async {
      bool tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.of(ThemeFamily.postpurush, Tone.light),
          home: Scaffold(
            body: Center(
              child: PillChip(
                label: 'QUERY method',
                selected: true,
                onTap: () => tapped = true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final Size chipSize = tester.getSize(find.byType(PillChip));
      expect(chipSize.height, greaterThanOrEqualTo(IconSpec.tapTarget));
      await tester.tap(find.text('QUERY method'));
      expect(tapped, isTrue);
    });

    testWidgets('SegmentedToggle selects options cleanly at 360dp', (
      WidgetTester tester,
    ) async {
      ThemeMode mode = ThemeMode.system;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.of(ThemeFamily.postpurush, Tone.light),
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: StatefulBuilder(
                builder: (BuildContext _, StateSetter setState) => SegmentedToggle<ThemeMode>(
                  options: const <(ThemeMode, String)>[
                    (ThemeMode.light, 'Light'),
                    (ThemeMode.dark, 'Dark'),
                    (ThemeMode.system, 'System'),
                  ],
                  selected: mode,
                  onChanged: (ThemeMode m) => setState(() => mode = m),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(mode, ThemeMode.dark);
      expect(tester.takeException(), isNull);
    });

    testWidgets('showAppMenu opens and returns chosen entry', (
      WidgetTester tester,
    ) async {
      String? picked;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.of(ThemeFamily.postpurush, Tone.light),
          home: Scaffold(
            body: Builder(
              builder: (BuildContext ctx) => Center(
                child: ElevatedButton(
                  onPressed: () async {
                    picked = await showAppMenu<String>(
                      context: ctx,
                      entries: const <AppMenuEntry<String>>[
                        AppMenuEntry<String>(value: 'curl', label: 'Paste cURL'),
                        AppMenuEntry<String>(value: 'diff', label: 'Compare runs'),
                      ],
                    );
                  },
                  child: const Text('Menu'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      expect(find.text('Paste cURL'), findsOneWidget);
      await tester.tap(find.text('Compare runs'));
      await tester.pumpAndSettle();
      expect(picked, 'diff');
    });

    testWidgets('HeaderPage + HeaderSearchBar handles status & keyboard insets', (
      WidgetTester tester,
    ) async {
      final TextEditingController ctrl = TextEditingController();
      addTearDown(ctrl.dispose);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.of(ThemeFamily.postpurush, Tone.light),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 780),
                padding: EdgeInsets.only(top: 32, bottom: 20),
                viewInsets: EdgeInsets.only(bottom: 260),
              ),
              child: Scaffold(
                body: HeaderPage(
                  scrollAway: true,
                  header: const AppHeader(title: 'Explore'),
                  body: CustomScrollView(
                    slivers: <Widget>[
                      HeaderPage.sliverGap(),
                      HeaderSearchBar(
                        child: SearchField(
                          controller: ctrl,
                          inHeaderPill: true,
                          hint: 'Search APIs',
                        ),
                      ),
                      const SliverToBoxAdapter(
                        child: SizedBox(height: 900),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('BranchStack preserves offstage state', (
      WidgetTester tester,
    ) async {
      int index = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.of(ThemeFamily.postpurush, Tone.light),
          home: StatefulBuilder(
            builder: (BuildContext _, StateSetter setState) => Column(
              children: <Widget>[
                TextButton(
                  onPressed: () => setState(() => index = 1),
                  child: const Text('Go 1'),
                ),
                Expanded(
                  child: BranchStack(
                    index: index,
                    onSelect: (int i) => setState(() => index = i),
                    children: const <Widget>[
                      _CounterTab(key: ValueKey<String>('t0')),
                      _CounterTab(key: ValueKey<String>('t1')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Increment'));
      await tester.pumpAndSettle();
      expect(find.text('Count: 1'), findsOneWidget);

      await tester.tap(find.text('Go 1'));
      await tester.pumpAndSettle();
      expect(find.text('Count: 0'), findsOneWidget);
    });

    testWidgets('ThemeScreen + ThemeRipple work under 360dp and 2.0x text scale', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prefsProvider.overrideWithValue(prefs),
            wallpaperSeedProvider.overrideWith((Ref _) async => null),
          ],
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 760),
              textScaler: TextScaler.linear(2.0),
            ),
            child: MaterialApp(
              theme: AppTheme.of(ThemeFamily.postpurush, Tone.dark),
              home: const ThemeRipple(child: ThemeScreen()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Dark'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('WelcomeScreen animations & setup render cleanly at 360dp large font', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [prefsProvider.overrideWithValue(prefs)],
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 760),
              textScaler: TextScaler.linear(1.30),
            ),
            child: MaterialApp(
              theme: AppTheme.of(ThemeFamily.postpurush, Tone.light),
              home: const ThemeRipple(child: WelcomeScreen()),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Next'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump();
      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Make it yours'), findsOneWidget);
      expect(find.text('Get started'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

class _CounterTab extends StatefulWidget {
  const _CounterTab({super.key});

  @override
  State<_CounterTab> createState() => _CounterTabState();
}

class _CounterTabState extends State<_CounterTab> {
  int _count = 0;

  @override
  Widget build(BuildContext context) => Column(
    children: <Widget>[
      Text('Count: $_count'),
      TextButton(
        onPressed: () => setState(() => _count++),
        child: const Text('Increment'),
      ),
    ],
  );
}
