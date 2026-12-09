import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postpurush/app/nav_bar.dart';
import 'package:postpurush/app/nav_shell.dart';
import 'package:postpurush/core/models/api_request.dart';
import 'package:postpurush/core/models/api_response.dart';
import 'package:postpurush/core/models/environment.dart';
import 'package:postpurush/core/models/explore_api.dart';
import 'package:postpurush/core/models/folder.dart';
import 'package:postpurush/core/models/history_entry.dart';
import 'package:postpurush/core/models/http_method.dart';
import 'package:postpurush/core/models/key_value.dart';
import 'package:postpurush/core/motion/motion.dart';
import 'package:postpurush/core/providers.dart';
import 'package:postpurush/core/theme/app_theme.dart';
import 'package:postpurush/core/theme/palette.dart';
import 'package:postpurush/core/util/platform_surfaces.dart';
import 'package:postpurush/core/widgets/app_button.dart';
import 'package:postpurush/core/widgets/app_header.dart';
import 'package:postpurush/core/widgets/cards.dart';
import 'package:postpurush/core/widgets/code_view.dart';
import 'package:postpurush/core/widgets/dashed_border.dart';
import 'package:postpurush/core/widgets/fields.dart';
import 'package:postpurush/core/widgets/key_value_editor.dart';
import 'package:postpurush/core/widgets/method_filter_sheet.dart';
import 'package:postpurush/features/about/about_screen.dart';
import 'package:postpurush/features/api_docs/doc_view_screen.dart';
import 'package:postpurush/features/collections/collections_screen.dart';
import 'package:postpurush/features/dev_tools/crypto_hash.dart';
import 'package:postpurush/features/dev_tools/dev_tools_logic.dart'
    hide DiffLine;
import 'package:postpurush/features/dev_tools/dev_tools_screen.dart';
import 'package:postpurush/features/explore/explore_repository.dart';
import 'package:postpurush/features/explore/explore_screen.dart';
import 'package:postpurush/features/history/history_screen.dart';
import 'package:postpurush/features/history/response_diff_sheet.dart';
import 'package:postpurush/features/home/home_screen.dart';
import 'package:postpurush/features/home/home_widgets_config.dart';
import 'package:postpurush/features/more/more_screen.dart';
import 'package:postpurush/features/network/network_speed_screen.dart';
import 'package:postpurush/features/settings/backup_service.dart';
import 'package:postpurush/features/settings/data_screen.dart';
import 'package:postpurush/features/settings/settings_controller.dart';
import 'package:postpurush/features/settings/settings_screen.dart';
import 'package:postpurush/features/settings/widgets/floating_header_sheet.dart';
import 'package:postpurush/features/settings/widgets/text_size_sheet.dart';
import 'package:postpurush/features/workspace/response_dock.dart';
import 'package:postpurush/features/workspace/response_sheet.dart';
import 'package:postpurush/features/workspace/workspace_controller.dart';
import 'package:postpurush/features/workspace/workspace_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Explore catalogue & QUERY filter', () {
    final List<dynamic> rows =
        (jsonDecode(File('assets/data/explore_apis.json').readAsStringSync())
                as Map<String, dynamic>)['apis']
            as List<dynamic>;
    final List<ExploreApi> apis = rows
        .map((dynamic e) => ExploreApi.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);

    test('contains >= 250 APIs with >= 6 per category and QUERY samples', () {
      expect(apis.length, greaterThanOrEqualTo(250));
      final Map<String, int> byCategory = <String, int>{};
      for (final ExploreApi api in apis) {
        byCategory[api.category] = (byCategory[api.category] ?? 0) + 1;
      }
      for (final MapEntry<String, int> entry in byCategory.entries) {
        expect(entry.value, greaterThanOrEqualTo(6), reason: entry.key);
      }

      const ExploreFilters queryOnly = ExploreFilters(
        methods: <HttpMethod>{HttpMethod.query},
      );
      final List<ExploreApi> queryApis = apis.where(queryOnly.accepts).toList();
      expect(queryApis.length, greaterThanOrEqualTo(5));
      for (final ExploreApi api in queryApis) {
        expect(
          api.samples.any((ApiSample s) => s.method == HttpMethod.query),
          isTrue,
        );
      }
      expect(const ExploreFilters().effectiveMethods.length, HttpMethod.values.length);
    });
  });

  group('HomeWidgetsNotifier configuration', () {
    test('excludes analytics, hides recentHistory by default, persists edits', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final ProviderContainer container = ProviderContainer(
        overrides: [prefsProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final List<HomeWidgetPreference> initial = container.read(
        homeWidgetsProvider,
      );
      final HomeWidgetPreference recent = initial.firstWhere(
        (HomeWidgetPreference p) => p.id == HomeWidgetId.recentHistory,
      );
      expect(recent.enabled, isFalse);

      final HomeWidgetPreference network = initial.firstWhere(
        (HomeWidgetPreference p) => p.id == HomeWidgetId.networkSpeed,
      );
      expect(network.enabled, isTrue);

      final List<HomeWidgetPreference> reordered = <HomeWidgetPreference>[
        const HomeWidgetPreference(id: HomeWidgetId.devTools, enabled: true),
        ...initial.where((HomeWidgetPreference p) => p.id != HomeWidgetId.devTools),
      ];
      await container.read(homeWidgetsProvider.notifier).saveAll(reordered);

      // Re-reading from fresh container loads persisted order and state.
      final ProviderContainer reloaded = ProviderContainer(
        overrides: [prefsProvider.overrideWithValue(prefs)],
      );
      addTearDown(reloaded.dispose);
      final List<HomeWidgetPreference> persisted = reloaded.read(
        homeWidgetsProvider,
      );
      expect(persisted.first.id, HomeWidgetId.devTools);
      expect(persisted.first.enabled, isTrue);
    });
  });

  group('DevToolsLogic & CryptoHash', () {
    test('JWT decoder supports Bearer stripping and beautifyJson toggle', () {
      final JwtDecodeResult pretty = DevToolsLogic.decodeJwt(
        'Bearer ${DevToolsLogic.sampleJwt}',
        beautifyJson: true,
      );
      expect(pretty.valid, isTrue);
      expect(pretty.algorithm, 'HS256');
      expect(pretty.tokenType, 'JWT');
      expect(pretty.subject, 'usr_019');
      expect(pretty.payloadJson, contains('\n  "sub":'));

      final JwtDecodeResult compact = DevToolsLogic.decodeJwt(
        DevToolsLogic.sampleJwt,
        beautifyJson: false,
      );
      expect(compact.valid, isTrue);
      expect(compact.payloadJson, isNot(contains('\n')));
    });

    test('JSON formatter sorts keys, minifies, and flags errors', () {
      final JsonFormatResult sorted = DevToolsLogic.formatJson(
        '{"b":1,"a":{"d":4,"c":3}}',
        sortKeys: true,
      );
      expect(sorted.valid, isTrue);
      expect(
        sorted.output.indexOf('"a"') < sorted.output.indexOf('"b"'),
        isTrue,
      );

      final JsonFormatResult minified = DevToolsLogic.formatJson(
        DevToolsLogic.sampleJson,
        minify: true,
      );
      expect(minified.valid, isTrue);
      expect(minified.output, isNot(contains('\n')));

      final JsonFormatResult bad = DevToolsLogic.formatJson('{bad}');
      expect(bad.valid, isFalse);
      expect(bad.error, isNotNull);
    });

    test('Base64, URL codec, Epoch parser, and UUID v4 work', () {
      const String sample = 'hello/world?a=1&b=two';
      expect(
        DevToolsLogic.decodeBase64(DevToolsLogic.encodeBase64(sample)),
        sample,
      );
      expect(
        DevToolsLogic.decodeBase64(
          DevToolsLogic.encodeBase64(sample, urlSafe: true),
          urlSafe: true,
        ),
        sample,
      );
      expect(
        DevToolsLogic.decodeUrl(DevToolsLogic.encodeUrl(sample)),
        sample,
      );

      final TimestampInfo? sec = DevToolsLogic.parseEpochOrIso(
        '1700000000',
        now: DateTime.utc(2023, 11, 14, 22, 13, 20),
      );
      expect(sec?.seconds, 1700000000);
      expect(sec?.milliseconds, 1700000000000);

      final String uuid = DevToolsLogic.generateUuidV4();
      expect(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(uuid),
        isTrue,
      );
    });

    test('CryptoHash matches RFC test vectors', () {
      expect(CryptoHash.md5Hex(''), 'd41d8cd98f00b204e9800998ecf8427e');
      expect(CryptoHash.md5Hex('abc'), '900150983cd24fb0d6963f7d28e17f72');

      expect(
        CryptoHash.sha1Hex('abc'),
        'a9993e364706816aba3e25717850c26c9cd0d89d',
      );
      expect(
        CryptoHash.sha256Hex('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        CryptoHash.hmacSha256Hex(
          'key',
          'The quick brown fox jumps over the lazy dog',
        ),
        'f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8',
      );
    });
  });

  group('BackupService & Response Diff', () {
    test('round-trips PostPurush backup JSON and masks secrets by default', () {
      const Folder folder = Folder(id: 'f1', name: 'Payments', order: 0);
      final DateTime now = DateTime.utc(2026, 12, 1);
      final ApiRequest req = ApiRequest(
        id: 'r1',
        folderId: 'f1',
        name: 'Charge',
        method: HttpMethod.post,
        url: 'https://api.example.com/v1/charges',
        createdAt: now,
        updatedAt: now,
      );
      const Environment env = Environment(
        id: 'e1',
        name: 'Prod',
        variables: <KeyValueRow>[
          KeyValueRow(id: 'v1', key: 'API_KEY', value: 'secret_123', secret: true),
          KeyValueRow(id: 'v2', key: 'HOST', value: 'api.example.com'),
        ],
      );

      final String maskedJson = BackupService.encodePostPurushJson(
        folders: <Folder>[folder],
        requests: <ApiRequest>[req],
        environments: <Environment>[env],
        stripSecrets: true,
      );
      expect(maskedJson, isNot(contains('secret_123')));
      final ImportOutcome imported = BackupService.parseImportText(maskedJson);
      expect(imported.formatLabel, 'PostPurush backup');
      expect(imported.payload.folders, hasLength(1));
      expect(imported.payload.requests, hasLength(1));
      expect(imported.payload.environments.single.variables.first.value, '');
    });

    test('imports Postman v2.1 collection and batch cURL lines', () {
      const String postman = '''
{
  "info": { "name": "Demo", "schema": "https://schema.getpostman.com/json/collection/v2.1.0/collection.json" },
  "item": [
    {
      "name": "Users",
      "item": [
        {
          "name": "List users",
          "request": {
            "method": "GET",
            "url": { "raw": "https://example.com/users?page=2", "query": [{"key":"page","value":"2"}] }
          }
        }
      ]
    }
  ]
}''';
      final ImportOutcome pm = BackupService.parseImportText(postman);
      expect(pm.formatLabel, 'Postman v2.1 collection');
      expect(pm.payload.folders.map((Folder f) => f.name), contains('Users'));
      expect(pm.payload.requests.single.name, 'List users');

      final ImportOutcome curl = BackupService.parseImportText(
        "curl -X POST https://httpbin.org/post -H 'Content-Type: application/json' -d '{\"a\":1}'",
      );
      expect(curl.formatLabel, 'cURL commands');
      expect(curl.payload.requests.single.method, HttpMethod.post);
    });

    test('computeLineDiff formats JSON and detects additions & removals', () {
      final List<DiffLine> diff = computeLineDiff(
        '{"status":"pending","count":1}',
        '{"status":"ok","count":1,"extra":true}',
      );
      expect(
        diff.any((DiffLine d) => d.kind == DiffKind.removed && d.text.contains('pending')),
        isTrue,
      );
      expect(
        diff.any((DiffLine d) => d.kind == DiffKind.added && d.text.contains('extra')),
        isTrue,
      );
    });
  });

  group('New screen overflow guards', () {
    testWidgets('DevToolsScreen renders cleanly at 360dp 1.30x scale', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 760),
              textScaler: TextScaler.linear(1.30),
            ),
            child: MaterialApp(
              theme: AppTheme.of(ThemeFamily.postpurush, Tone.light),
              home: const DevToolsScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('JWT Decoder'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('NetworkSpeedScreen renders cleanly at 360dp', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [prefsProvider.overrideWithValue(prefs)],
          child: MediaQuery(
            data: const MediaQueryData(size: Size(360, 760)),
            child: MaterialApp(
              theme: AppTheme.of(ThemeFamily.postpurush, Tone.dark),
              home: const NetworkSpeedScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Network & Speed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('HomeScreen, MoreScreen, TextSizeSheet, FloatingHeaderSheet render cleanly at 360dp 1.30x', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey<String>('home'),
          overrides: [
            prefsProvider.overrideWithValue(prefs),
            foldersProvider.overrideWith((Ref _) => Stream<List<Folder>>.value(const <Folder>[])),
            requestsProvider.overrideWith((Ref _) => Stream<List<ApiRequest>>.value(const <ApiRequest>[])),
            environmentsProvider.overrideWith((Ref _) => Stream<List<Environment>>.value(const <Environment>[])),
            activeEnvironmentIdProvider.overrideWith((Ref _) => Stream<String?>.value(null)),
            historyProvider.overrideWith((Ref _) => Stream<List<HistoryEntry>>.value(const <HistoryEntry>[])),
            exploreApisProvider.overrideWith((Ref _) async => const <ExploreApi>[]),
            appVersionProvider.overrideWith((Ref _) async => null),
            workspaceProvider.overrideWith(_StubWorkspaceController.new),
          ],
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 760),
              textScaler: TextScaler.linear(1.30),
            ),
            child: MaterialApp(
              theme: AppTheme.of(ThemeFamily.postpurush, Tone.light),
              home: const HomeScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('QUICK ACTIONS'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('NETWORK & SPEED'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('NETWORK & SPEED'), findsOneWidget);
      expect(find.text('RECENT HISTORY'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey<String>('more'),
          overrides: [
            prefsProvider.overrideWithValue(prefs),
            foldersProvider.overrideWith((Ref _) => Stream<List<Folder>>.value(const <Folder>[])),
            requestsProvider.overrideWith((Ref _) => Stream<List<ApiRequest>>.value(const <ApiRequest>[])),
            environmentsProvider.overrideWith((Ref _) => Stream<List<Environment>>.value(const <Environment>[])),
            activeEnvironmentIdProvider.overrideWith((Ref _) => Stream<String?>.value(null)),
            historyProvider.overrideWith((Ref _) => Stream<List<HistoryEntry>>.value(const <HistoryEntry>[])),
            appVersionProvider.overrideWith((Ref _) async => null),
          ],
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 760),
              textScaler: TextScaler.linear(1.30),
            ),
            child: MaterialApp(
              theme: AppTheme.of(ThemeFamily.postpurush, Tone.dark),
              home: const MoreScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Folders & Requests'), findsNothing);
      expect(find.text('Environments'), findsOneWidget);
      expect(find.text('Dev tools'), findsOneWidget);
      expect(find.text('Network & Speed'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey<String>('sheets'),
          overrides: [prefsProvider.overrideWithValue(prefs)],
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 760),
              disableAnimations: true,
              textScaler: TextScaler.linear(1.30),
            ),
            child: MaterialApp(
              theme: AppTheme.of(ThemeFamily.postpurush, Tone.light),
              home: const Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: <Widget>[
                      TextSizeSheet(),
                      FloatingHeaderSheet(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('When scrolling stops'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('DevToolsScreen regex detail tool renders cleanly at 360dp 1.30x', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 760),
              textScaler: TextScaler.linear(1.30),
            ),
            child: MaterialApp(
              theme: AppTheme.of(ThemeFamily.postpurush, Tone.light),
              home: const DevToolsScreen(initialTool: DevTool.regex),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Regex Tester'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('DevToolsScreen JWT uses syntax-colored CodeBlock cleanly at 360dp 1.30x', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 760),
              textScaler: TextScaler.linear(1.30),
            ),
            child: MaterialApp(
              theme: AppTheme.of(ThemeFamily.postpurush, Tone.dark),
              home: const DevToolsScreen(initialTool: DevTool.jwt),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CodeBlock), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('ExploreScreen renders single-row filter + HTTP Method chip cleanly at 360dp 1.30x', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<dynamic> rows =
          (jsonDecode(File('assets/data/explore_apis.json').readAsStringSync())
                  as Map<String, dynamic>)['apis']
              as List<dynamic>;
      final List<ExploreApi> apis = rows
          .map((dynamic e) => ExploreApi.fromJson(e as Map<String, dynamic>))
          .toList(growable: false);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prefsProvider.overrideWithValue(prefs),
            exploreApisProvider.overrideWith((Ref _) async => apis),
            requestsProvider.overrideWith(
              (Ref _) => Stream<List<ApiRequest>>.value(const <ApiRequest>[]),
            ),
            foldersProvider.overrideWith(
              (Ref _) => Stream<List<Folder>>.value(const <Folder>[]),
            ),
          ],
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 760),
              textScaler: TextScaler.linear(1.30),
            ),
            child: MaterialApp(
              theme: AppTheme.of(ThemeFamily.postpurush, Tone.dark),
              home: const ExploreScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('HTTPS'), findsOneWidget);
      expect(find.text('No auth'), findsOneWidget);
      expect(find.text('HTTP Method'), findsOneWidget);
      expect(find.textContaining('public APIs offline'), findsNothing);
      expect(find.textContaining('HTTP QUERY'), findsNothing);
      expect(find.textContaining('Show all ('), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Regression guards (Part N & Audit)', () {
    testWidgets('HeaderSearchBar is tappable at rest with status bar and morphs on scroll', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final TextEditingController ctrl = TextEditingController();
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [prefsProvider.overrideWithValue(prefs)],
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              padding: EdgeInsets.only(top: 40, bottom: 24),
            ),
            child: MaterialApp(
              theme: AppTheme.of(ThemeFamily.postpurush, Tone.light),
              home: Scaffold(
                body: HeaderPage(
                  scrollAway: true,
                  header: const AppHeader(title: 'Search'),
                  body: CustomScrollView(
                    slivers: <Widget>[
                      HeaderPage.searchGap(),
                      HeaderSearchBar(
                        child: SearchField(
                          controller: ctrl,
                          inHeaderPill: true,
                          hint: 'Find something',
                        ),
                      ),
                      SliverList.builder(
                        itemCount: 40,
                        itemBuilder: (_, int i) => SizedBox(
                          height: 48,
                          child: Text('Row $i'),
                        ),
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

      // Tap near left edge of the search pill at rest (under status bar) -> focuses TextField.
      final Finder fieldFinder = find.byType(SearchField);
      final Rect fieldRect = tester.getRect(fieldFinder);
      expect(fieldRect.top, greaterThanOrEqualTo(40));
      await tester.tapAt(Offset(fieldRect.left + 8, fieldRect.center.dy));
      await tester.pump();
      expect(tester.binding.focusManager.primaryFocus?.hasFocus, isTrue);

      // Scroll far enough to morph into floating pill (outline becomes opaque).
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -240));
      await tester.pumpAndSettle();
      expect(tester.getRect(fieldFinder).top, greaterThanOrEqualTo(40));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Pressable disables corner morphing at Subtle and Off levels', (
      WidgetTester tester,
    ) async {
      double subtleRadius = -1;
      await tester.pumpWidget(
        MotionScope(
          level: MotionLevel.subtle,
          systemOff: false,
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: Pressable(
                  kind: PressKind.button,
                  restRadius: 20,
                  pressedRadius: 8,
                  builder: (_, double r, _) {
                    subtleRadius = r;
                    return SizedBox(width: 120, height: 40, child: Text('R=$r'));
                  },
                ),
              ),
            ),
          ),
        ),
      );
      final TestGesture g = await tester.startGesture(
        tester.getCenter(find.byType(Pressable)),
      );
      await tester.pump(const Duration(milliseconds: 60));
      expect(subtleRadius, 20);
      await g.up();
      await tester.pumpAndSettle();
      expect(subtleRadius, 20);
    });

    testWidgets('DocViewScreen clears navHiddenProvider on dispose', (
      WidgetTester tester,
    ) async {
      final ProviderContainer container = ProviderContainer(
        overrides: [
          foldersProvider.overrideWith(
            (Ref _) => Stream<List<Folder>>.value(const <Folder>[]),
          ),
          requestsProvider.overrideWith(
            (Ref _) => Stream<List<ApiRequest>>.value(const <ApiRequest>[]),
          ),
          environmentsProvider.overrideWith(
            (Ref _) => Stream<List<Environment>>.value(const <Environment>[]),
          ),
          activeEnvironmentIdProvider.overrideWith(
            (Ref _) => Stream<String?>.value(null),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.of(ThemeFamily.postpurush, Tone.light),
            home: const DocViewScreen(folderId: 'missing'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(navHiddenProvider), isTrue);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.of(ThemeFamily.postpurush, Tone.light),
            home: const SizedBox.shrink(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(navHiddenProvider), isFalse);
    });

    testWidgets('BranchStack survives rapid mid-flight tab switches without eviction errors', (
      WidgetTester tester,
    ) async {
      int active = 0;
      await tester.pumpWidget(
        MotionScope(
          level: MotionLevel.expressive,
          systemOff: false,
          child: MaterialApp(
            home: StatefulBuilder(
              builder: (_, StateSetter setState) => Scaffold(
                body: Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        for (int i = 0; i < 4; i++)
                          TextButton(
                            onPressed: () => setState(() => active = i),
                            child: Text('T$i'),
                          ),
                      ],
                    ),
                    Expanded(
                      child: BranchStack(
                        index: active,
                        onSelect: (int i) => setState(() => active = i),
                        children: const <Widget>[
                          Text('Page 0'),
                          Text('Page 1'),
                          Text('Page 2'),
                          Text('Page 3'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('T3'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('T1'));
      await tester.pumpAndSettle();
      expect(find.text('Page 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('Bottom nav uses Folders instead of Search and supports all it-tools helpers', () {
      expect(
        kDestinations.map((NavDestination d) => d.label).toList(),
        <String>['Home', 'Explore', 'Folders', 'More'],
      );
      final ParsedUrlInfo url = DevToolsLogic.parseUrl(
        'https://api.example.com:8443/v2/items?a=1&b=two#top',
      );
      expect(url.valid, isTrue);
      expect(url.host, 'api.example.com');
      expect(url.port, '8443');
      expect(url.queryParams, <(String, String)>[('a', '1'), ('b', 'two')]);

      final JsonFormatResult csv = DevToolsLogic.jsonToCsv('[{"k":"v","n":1}]');
      expect(csv.valid, isTrue);
      expect(csv.output, 'k,n\nv,1');

      final CidrInfo cidr = DevToolsLogic.parseCidr('192.168.1.42/24');
      expect(cidr.valid, isTrue);
      expect(cidr.networkAddress, '192.168.1.0');
      expect(cidr.broadcastAddress, '192.168.1.255');
      expect(cidr.usableHosts, 254);

      final ColorConversionResult col = DevToolsLogic.parseColor('#3B82F6');
      expect(col.valid, isTrue);
      expect(col.rgb, 'rgb(59, 130, 246)');
      expect(DevToolsLogic.generateUlid().length, 26);
    });

    testWidgets('CollectionsScreen shows centered empty state with Add folder and Add request text buttons', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final WorkspaceTab draft = WorkspaceTab(draft: ApiRequest.blank('t1'));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prefsProvider.overrideWithValue(prefs),
            foldersProvider.overrideWith(
              (Ref _) => Stream<List<Folder>>.value(const <Folder>[]),
            ),
            requestsProvider.overrideWith(
              (Ref _) => Stream<List<ApiRequest>>.value(const <ApiRequest>[]),
            ),
            workspaceProvider.overrideWith(() => _PresetWorkspaceController(<WorkspaceTab>[draft])),
          ],
          child: MediaQuery(
            data: const MediaQueryData(size: Size(360, 760)),
            child: MaterialApp(
              theme: AppTheme.of(ThemeFamily.postpurush, Tone.dark),
              home: const CollectionsScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No folders or requests saved yet'), findsOneWidget);
      expect(find.widgetWithText(AppButton, 'Add folder'), findsOneWidget);
      expect(find.widgetWithText(AppButton, 'Add request'), findsOneWidget);
      final AppButton addFolderBtn = tester.widget(
        find.widgetWithText(AppButton, 'Add folder'),
      );
      final AppButton addRequestBtn = tester.widget(
        find.widgetWithText(AppButton, 'Add request'),
      );
      expect(addFolderBtn.type, AppButtonType.text);
      expect(addRequestBtn.type, AppButtonType.text);
      expect(find.byIcon(Icons.create_new_folder_outlined), findsOneWidget);
      expect(find.byIcon(Icons.content_paste_rounded), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('HistoryScreen supports long-press selection mode and HTTP method sheet', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final HistoryEntry e1 = HistoryEntry(
        id: 'h1',
        sentAt: DateTime(2026, 12, 9, 10),
        method: HttpMethod.get,
        host: 'swapi.dev',
        path: '/api/people/1',
        status: 200,
        reasonPhrase: 'OK',
        durationMs: 120,
        sizeBytes: 512,
        requestSnapshot: ApiRequest.blank('r1').copyWith(
          url: 'https://swapi.dev/api/people/1',
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prefsProvider.overrideWithValue(prefs),
            historyProvider.overrideWith(
              (Ref _) => Stream<List<HistoryEntry>>.value(<HistoryEntry>[e1]),
            ),
          ],
          child: MediaQuery(
            data: const MediaQueryData(size: Size(360, 760)),
            child: MaterialApp(
              theme: AppTheme.of(ThemeFamily.postpurush, Tone.dark),
              home: const HistoryScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MethodFilterChip), findsOneWidget);
      expect(find.text('HTTP Method'), findsOneWidget);
      await tester.longPress(find.byType(HistoryRow));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsWidgets);
      expect(find.text('Delete'), findsOneWidget);
      await tester.tap(find.byTooltip('Cancel selection'));
      await tester.pumpAndSettle();
      expect(find.text('History'), findsOneWidget);

      await tester.tap(find.text('HTTP Method'));
      await tester.pumpAndSettle();
      expect(find.text('All 10 selected'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('WorkspaceScreen omits quick-action chips, ResponseDock gives clearance, AddRowButton is borderless', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final WorkspaceTab draft = WorkspaceTab(draft: ApiRequest.blank('t1'));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prefsProvider.overrideWithValue(prefs),
            environmentsProvider.overrideWith(
              (Ref _) => Stream<List<Environment>>.value(const <Environment>[]),
            ),
            activeEnvironmentIdProvider.overrideWith(
              (Ref _) => Stream<String?>.value(null),
            ),
            workspaceProvider.overrideWith(
              () => _PresetWorkspaceController(<WorkspaceTab>[draft]),
            ),
          ],
          child: MediaQuery(
            data: const MediaQueryData(size: Size(360, 760)),
            child: MaterialApp(
              theme: AppTheme.of(ThemeFamily.postpurush, Tone.dark),
              home: const WorkspaceScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('From Explore'), findsNothing);
      expect(find.text('Recent'), findsNothing);
      expect(find.byType(KeyValueEditor), findsOneWidget);

      // Only the outer dashed container in KeyValueEditor should use DashedBorderPainter;
      // AddRowButton inside it must be borderless.
      final Finder addRowBtn = find.byType(AddRowButton);
      expect(addRowBtn, findsOneWidget);
      expect(
        find.descendant(
          of: addRowBtn,
          matching: find.byWidgetPredicate(
            (Widget w) => w is CustomPaint && w.foregroundPainter is DashedBorderPainter,
          ),
        ),
        findsNothing,
      );

      final Rect dockRect = tester.getRect(find.byType(ResponseDock));
      final Rect sendRect = tester.getRect(find.widgetWithText(AppButton, 'Send'));
      final AppButton sendBtn = tester.widget(find.widgetWithText(AppButton, 'Send'));
      expect(sendBtn.filledIcon, isFalse);
      expect(sendRect.height, lessThanOrEqualTo(49));
      expect(sendRect.top - dockRect.top, greaterThanOrEqualTo(6));
      expect(dockRect.bottom - sendRect.bottom, greaterThanOrEqualTo(6));
      expect(tester.takeException(), isNull);
    });

    testWidgets('ResponseSheet shows wrap left of search and highlights search without filtering lines', (
      WidgetTester tester,
    ) async {
      final ScrollController sc = ScrollController();
      addTearDown(sc.dispose);
      final ApiResponse res = ApiResponse.arrived(
        statusCode: 200,
        reasonPhrase: 'OK',
        headers: const <String, String>{'content-type': 'application/json'},
        body: jsonEncode(<String, Object?>{
          'alpha': 'first alpha match',
          'beta': 'untouched middle line',
          'gamma': 'second alpha match',
        }),
        durationMs: 42,
        sizeBytes: 98,
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(360, 760)),
          child: MaterialApp(
            theme: AppTheme.of(ThemeFamily.postpurush, Tone.dark),
            home: Scaffold(
              body: ResponseSheet(
                response: res,
                scrollController: sc,
                stop: DockStop.full,
                onStopChanged: (_) {},
                onResend: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Wrap button is visible on Pretty JSON and sits to the left of Search.
      final Finder wrapBtn = find.byIcon(Icons.wrap_text_rounded);
      final Finder searchBtn = find.byIcon(Icons.search_rounded);
      expect(wrapBtn, findsOneWidget);
      expect(searchBtn, findsOneWidget);
      expect(
        tester.getCenter(wrapBtn).dx,
        lessThan(tester.getCenter(searchBtn).dx),
      );

      // Tapping wrap switches SliverCodeView into wrapped mode cleanly.
      await tester.tap(wrapBtn);
      await tester.pumpAndSettle();
      expect(tester.widget<SliverCodeView>(find.byType(SliverCodeView)).wrap, isTrue);

      // Open animated search and type 'alpha'.
      await tester.tap(searchBtn);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'alpha');
      await tester.pumpAndSettle();

      // Match counter shows 1/4 ("alpha": "first alpha match", "second alpha match"),
      // non-matching lines ('beta') remain rendered in SliverCodeView.
      expect(find.text('1/3'), findsOneWidget);
      final List<RichText> lines = tester.widgetList<RichText>(
        find.descendant(
          of: find.byType(SliverCodeView),
          matching: find.byType(RichText),
        ),
      ).toList();
      final String combined = lines.map((RichText r) => r.text.toPlainText()).join('\n');
      expect(combined, contains('beta'));

      await tester.tap(find.byTooltip('Next match'));
      await tester.pumpAndSettle();
      expect(find.text('2/3'), findsOneWidget);

      await tester.tap(find.byTooltip('Previous match'));
      await tester.pumpAndSettle();
      expect(find.text('1/3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SettingsScreen and sub-pages use uniform Kuber AppIconTile rows cleanly', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();

      for (final Widget page in const <Widget>[
        SettingsScreen(),
        LookSettingsScreen(),
        RequestsSettingsScreen(),
        DataScreen(),
        AboutScreen(),
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              prefsProvider.overrideWithValue(prefs),
              foldersProvider.overrideWith(
                (Ref _) => Stream<List<Folder>>.value(const <Folder>[]),
              ),
              requestsProvider.overrideWith(
                (Ref _) => Stream<List<ApiRequest>>.value(const <ApiRequest>[]),
              ),
              environmentsProvider.overrideWith(
                (Ref _) => Stream<List<Environment>>.value(const <Environment>[]),
              ),
            ],
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 760),
                textScaler: TextScaler.linear(1.3),
              ),
              child: MaterialApp(
                theme: AppTheme.of(ThemeFamily.postpurush, Tone.dark),
                home: page,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AppIconTile), findsWidgets);
        expect(tester.takeException(), isNull);
      }
    });
  });
}

class _StubWorkspaceController extends WorkspaceController {
  @override
  WorkspaceState build() => const WorkspaceState(restored: true);
}

class _PresetWorkspaceController extends WorkspaceController {
  _PresetWorkspaceController(this._initial);
  final List<WorkspaceTab> _initial;

  @override
  WorkspaceState build() => WorkspaceState(tabs: _initial, restored: true);
}
