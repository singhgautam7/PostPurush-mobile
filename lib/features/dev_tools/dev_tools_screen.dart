import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion/motion.dart';
import '../../core/routing/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_icon_button.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/chips.dart';
import '../../core/widgets/code_view.dart';
import '../../core/widgets/fields.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/states.dart';
import 'crypto_hash.dart';
import 'dev_tools_logic.dart';

enum DevToolCategory {
  security('Security & Tokens'),
  jsonFormats('JSON & Data Formats'),
  webNetwork('Web, HTTP & Network'),
  codecsConverters('Codecs & Converters'),
  textUtilities('Text & Dev Utilities');

  const DevToolCategory(this.title);

  final String title;
}

/// Offline developer toolkit inspired by `it-tools.tech`.
enum DevTool {
  jwt(
    'JWT Decoder',
    'Inspect header, claims, expiry and colored JSON',
    Icons.key_rounded,
    DevToolCategory.security,
  ),
  hash(
    'Hash & HMAC',
    'MD5, SHA-1, SHA-256 and HMAC-SHA256 digests',
    Icons.fingerprint_rounded,
    DevToolCategory.security,
  ),
  tokenGen(
    'UUID, ULID & Token',
    'Generate UUID v4, ULIDs and random secret keys',
    Icons.generating_tokens_rounded,
    DevToolCategory.security,
  ),
  basicAuth(
    'Basic Auth Generator',
    'Build RFC 7617 Base64 Authorization headers',
    Icons.password_rounded,
    DevToolCategory.security,
  ),
  json(
    'JSON Formatter',
    'Syntax-colored JSON formatter, key sorter and minifier',
    Icons.data_object_rounded,
    DevToolCategory.jsonFormats,
  ),
  jsonCsv(
    'JSON <-> CSV',
    'Convert between JSON arrays and comma-separated rows',
    Icons.table_chart_outlined,
    DevToolCategory.jsonFormats,
  ),
  diff(
    'Text & JSON Diff',
    'Line-by-line comparison with additions and removals',
    Icons.compare_arrows_rounded,
    DevToolCategory.jsonFormats,
  ),
  urlParser(
    'URL Parser',
    'Break URLs into scheme, host, path and query JSON',
    Icons.link_rounded,
    DevToolCategory.webNetwork,
  ),
  httpStatuses(
    'HTTP Status Codes',
    'Searchable 1xx to 5xx HTTP status code guide',
    Icons.http_rounded,
    DevToolCategory.webNetwork,
  ),
  mimeTypes(
    'MIME Types',
    'Content-Type headers and file extension reference',
    Icons.snippet_folder_outlined,
    DevToolCategory.webNetwork,
  ),
  cidr(
    'IPv4 CIDR Calculator',
    'Compute network, broadcast, masks and host ranges',
    Icons.lan_outlined,
    DevToolCategory.webNetwork,
  ),
  encoding(
    'Base64 & URL Codec',
    'Standard/URL-safe Base64 and percent-encoding',
    Icons.swap_horiz_rounded,
    DevToolCategory.codecsConverters,
  ),
  htmlEntities(
    'HTML Entities',
    'Escape and unescape HTML character references',
    Icons.code_rounded,
    DevToolCategory.codecsConverters,
  ),
  timestamp(
    'Timestamp Converter',
    'Unix seconds, milliseconds and ISO-8601 dates',
    Icons.schedule_rounded,
    DevToolCategory.codecsConverters,
  ),
  baseConverter(
    'Integer Base Converter',
    'Convert between Binary, Octal, Decimal, Hex and Base36',
    Icons.calculate_outlined,
    DevToolCategory.codecsConverters,
  ),
  colorConverter(
    'Color Converter',
    'Translate HEX, RGB, RGBA and HSL with swatch preview',
    Icons.palette_outlined,
    DevToolCategory.codecsConverters,
  ),
  regex(
    'Regex Tester',
    'Live pattern matching, spans and capture groups',
    Icons.rule_rounded,
    DevToolCategory.textUtilities,
  ),
  caseConverter(
    'Case, Slug & Stats',
    'camelCase, snake_case, kebab-case, slugs and word stats',
    Icons.text_fields_rounded,
    DevToolCategory.textUtilities,
  ),
  cron(
    'Crontab Explainer',
    'Decode 5-field cron schedules into plain English',
    Icons.event_repeat_rounded,
    DevToolCategory.textUtilities,
  ),
  chmod(
    'Chmod Calculator',
    'Interactive UNIX permission matrix to octal & rwx',
    Icons.admin_panel_settings_outlined,
    DevToolCategory.textUtilities,
  );

  const DevTool(this.label, this.subtitle, this.icon, this.category);

  final String label;
  final String subtitle;
  final IconData icon;
  final DevToolCategory category;

  static DevTool? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    for (final DevTool t in DevTool.values) {
      if (t.name == raw) return t;
    }
    return null;
  }
}

/// Dev tools hub (matching Kuber's `ToolsHubScreen` directory) or a single tool
/// screen when [initialTool] is supplied.
class DevToolsScreen extends StatelessWidget {
  const DevToolsScreen({this.initialTool, super.key});

  final DevTool? initialTool;

  @override
  Widget build(BuildContext context) {
    final DevTool? tool = initialTool;
    if (tool != null) {
      return _DevToolDetailScreen(tool: tool);
    }
    return const _DevToolsHub();
  }
}

class _DevToolsHub extends StatefulWidget {
  const _DevToolsHub();

  @override
  State<_DevToolsHub> createState() => _DevToolsHubState();
}

class _DevToolsHubState extends State<_DevToolsHub> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openTool(DevTool t) {
    final GoRouter? router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(Routes.devTool(t.name));
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _DevToolDetailScreen(tool: t),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final String q = _query.trim().toLowerCase();
    final List<DevTool> filtered = q.isEmpty
        ? const <DevTool>[]
        : DevTool.values
            .where(
              (DevTool t) =>
                  t.label.toLowerCase().contains(q) ||
                  t.subtitle.toLowerCase().contains(q) ||
                  t.category.title.toLowerCase().contains(q),
            )
            .toList(growable: false);

    return Scaffold(
      backgroundColor: c.surface,
      body: HeaderPage(
        scrollAway: true,
        header: AppHeader(
          title: 'Dev tools',
          onBack: () => Navigator.of(context).maybePop(),
        ),
        body: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: <Widget>[
            HeaderPage.searchGap(),
            HeaderSearchBar(
              child: SearchField(
                controller: _search,
                inHeaderPill: true,
                hint: 'Search ${DevTool.values.length} offline tools',
                onChanged: (String v) => setState(() => _query = v),
              ),
            ),
            if (q.isNotEmpty) ...<Widget>[
              if (filtered.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No tools found',
                    message: 'Try another keyword like jwt, base64, json or url.',
                    topPadding: 40,
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.screen),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        SectionHeader(label: 'Matches · ${filtered.length}'),
                        const SizedBox(height: Space.row),
                        RowGroup(
                          children: <Widget>[
                            for (final DevTool t in filtered)
                              _ToolHubRow(tool: t, onTap: () => _openTool(t)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ] else ...<Widget>[
              for (int i = 0; i < DevToolCategory.values.length; i++)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    Space.screen,
                    i == 0 ? Space.sm : Space.section,
                    Space.screen,
                    0,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        SectionHeader(label: DevToolCategory.values[i].title),
                        const SizedBox(height: Space.row),
                        RowGroup(
                          children: <Widget>[
                            for (final DevTool t in DevTool.values)
                              if (t.category == DevToolCategory.values[i])
                                _ToolHubRow(
                                  tool: t,
                                  onTap: () => _openTool(t),
                                ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            SliverToBoxAdapter(
              child: SizedBox(
                height: Space.bottomSafe + MediaQuery.paddingOf(context).bottom,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolHubRow extends StatelessWidget {
  const _ToolHubRow({required this.tool, required this.onTap});

  final DevTool tool;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final AppColors c = context.colors;
    return AppRow(
      title: tool.label,
      subtitle: tool.subtitle,
      minHeight: 72,
      leading: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cs.secondaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(tool.icon, size: 22, color: cs.onSecondaryContainer),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: 20,
        color: c.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}

class _DevToolDetailScreen extends StatefulWidget {
  const _DevToolDetailScreen({required this.tool});

  final DevTool tool;

  @override
  State<_DevToolDetailScreen> createState() => _DevToolDetailScreenState();
}

class _DevToolDetailScreenState extends State<_DevToolDetailScreen> {
  // JWT
  final TextEditingController _jwtCtrl = TextEditingController(
    text: DevToolsLogic.sampleJwt,
  );
  bool _jwtBeautify = true;

  // JSON formatter
  final TextEditingController _jsonCtrl = TextEditingController(
    text: DevToolsLogic.sampleJson,
  );
  bool _jsonSortKeys = false;
  bool _jsonMinify = false;

  // JSON <-> CSV
  final TextEditingController _csvInputCtrl = TextEditingController(
    text: '[{"id":1,"name":"GET Users","active":true},{"id":2,"name":"POST Login","active":false}]',
  );
  bool _jsonToCsvMode = true;

  // Diff
  final TextEditingController _diffLeftCtrl = TextEditingController(
    text: '{\n  "version": 1,\n  "timeout": 3000,\n  "retries": 2\n}',
  );
  final TextEditingController _diffRightCtrl = TextEditingController(
    text: '{\n  "version": 2,\n  "timeout": 5000,\n  "followRedirects": true\n}',
  );

  // URL parser
  final TextEditingController _urlParseCtrl = TextEditingController(
    text: 'https://api.example.com:8443/v2/users?role=admin&active=true#claims',
  );

  // Base64 / URL codec
  final TextEditingController _codecCtrl = TextEditingController(
    text: 'hello=postpurush&method=QUERY',
  );
  bool _codecBase64Mode = true;
  bool _codecUrlSafe = false;
  bool _codecEncodeDirection = true;

  // HTML entities
  final TextEditingController _htmlCtrl = TextEditingController(
    text: '<div class="api">"GET /v1?a=1&b=2"</div>',
  );
  bool _htmlEncode = true;

  // Timestamp
  final TextEditingController _tsCtrl = TextEditingController(
    text: '${DateTime.now().millisecondsSinceEpoch ~/ 1000}',
  );

  // Integer base converter
  final TextEditingController _baseInputCtrl = TextEditingController(text: '255');
  int _inputRadix = 10;

  // Color converter
  final TextEditingController _colorCtrl = TextEditingController(text: '#3B82F6');

  // Hash / HMAC
  final TextEditingController _hashCtrl = TextEditingController(text: 'postpurush');
  final TextEditingController _hmacKeyCtrl = TextEditingController(text: 'secret-key');

  // UUID / ULID / Tokens
  final List<String> _uuids = <String>[
    DevToolsLogic.generateUuidV4(),
    DevToolsLogic.generateUuidV4(),
  ];
  String _ulid = DevToolsLogic.generateUlid();
  String _generatedToken = DevToolsLogic.generateToken();

  // Basic auth
  final TextEditingController _basicUserCtrl = TextEditingController(text: 'api-user');
  final TextEditingController _basicPassCtrl = TextEditingController(text: 'hunter2');

  // Regex
  final TextEditingController _regexPatternCtrl = TextEditingController(
    text: r'"(\w+)":\s*(\d+|true|false)',
  );
  final TextEditingController _regexInputCtrl = TextEditingController(
    text: DevToolsLogic.sampleJson,
  );

  // HTTP statuses & MIME filter
  final TextEditingController _statusFilterCtrl = TextEditingController();
  final TextEditingController _mimeFilterCtrl = TextEditingController();

  // IPv4 CIDR
  final TextEditingController _cidrCtrl = TextEditingController(
    text: '192.168.1.42/24',
  );

  // Case / Slug converter
  final TextEditingController _caseCtrl = TextEditingController(
    text: 'post_purush_api_client',
  );

  // Crontab
  final TextEditingController _cronCtrl = TextEditingController(
    text: '*/15 * * * *',
  );

  // Chmod: [owner(r,w,x), group(r,w,x), public(r,w,x)]
  int _ownerPerm = 7;
  int _groupPerm = 5;
  int _publicPerm = 5;

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _jwtCtrl,
      _jsonCtrl,
      _csvInputCtrl,
      _diffLeftCtrl,
      _diffRightCtrl,
      _urlParseCtrl,
      _codecCtrl,
      _htmlCtrl,
      _tsCtrl,
      _baseInputCtrl,
      _colorCtrl,
      _hashCtrl,
      _hmacKeyCtrl,
      _basicUserCtrl,
      _basicPassCtrl,
      _regexPatternCtrl,
      _regexInputCtrl,
      _statusFilterCtrl,
      _mimeFilterCtrl,
      _cidrCtrl,
      _caseCtrl,
      _cronCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _copy(String text, String label) {
    if (text.isEmpty) return;
    Clipboard.setData(ClipboardData(text: text));
    AppHaptics.confirm();
    AppSnackbar.info(context, '$label copied.');
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: widget.tool.label,
      subtitle: widget.tool.category.title,
      children: <Widget>[
        switch (widget.tool) {
          DevTool.jwt => _buildJwtTool(context),
          DevTool.json => _buildJsonTool(context),
          DevTool.jsonCsv => _buildJsonCsvTool(context),
          DevTool.diff => _buildDiffTool(context),
          DevTool.urlParser => _buildUrlParserTool(context),
          DevTool.httpStatuses => _buildHttpStatusTool(context),
          DevTool.mimeTypes => _buildMimeTypesTool(context),
          DevTool.cidr => _buildCidrTool(context),
          DevTool.encoding => _buildCodecTool(context),
          DevTool.htmlEntities => _buildHtmlEntitiesTool(context),
          DevTool.timestamp => _buildTimestampTool(context),
          DevTool.baseConverter => _buildBaseConverterTool(context),
          DevTool.colorConverter => _buildColorConverterTool(context),
          DevTool.hash => _buildHashTool(context),
          DevTool.tokenGen => _buildTokenGenTool(context),
          DevTool.basicAuth => _buildBasicAuthTool(context),
          DevTool.regex => _buildRegexTool(context),
          DevTool.caseConverter => _buildCaseTool(context),
          DevTool.cron => _buildCronTool(context),
          DevTool.chmod => _buildChmodTool(context),
        },
      ],
    );
  }

  Widget _buildJwtTool(BuildContext context) {
    final AppColors c = context.colors;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _jwtCtrl,
      builder: (BuildContext context, TextEditingValue val, _) {
        final JwtDecodeResult res = DevToolsLogic.decodeJwt(
          val.text,
          beautifyJson: _jwtBeautify,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.md,
          children: <Widget>[
            LabelledField(
              label: 'JWT token',
              controller: _jwtCtrl,
              hint: 'Paste header.payload.signature (or Bearer ...)',
              maxLines: 4,
              mono: true,
              trailing: AppIconButton(
                icon: Icons.paste_rounded,
                semanticLabel: 'Paste token',
                filled: false,
                onPressed: () async {
                  final ClipboardData? clip = await Clipboard.getData(
                    Clipboard.kTextPlain,
                  );
                  if (clip?.text != null && mounted) {
                    _jwtCtrl.text = clip!.text!.trim();
                  }
                },
              ),
            ),
            RowGroup(
              children: <Widget>[
                SwitchRow(
                  icon: Icons.auto_fix_high_rounded,
                  label: 'Beautify JSON',
                  note: _jwtBeautify
                      ? 'Indented syntax-colored JSON'
                      : 'Compact syntax-colored JSON',
                  value: _jwtBeautify,
                  onChanged: (bool v) => setState(() => _jwtBeautify = v),
                ),
              ],
            ),
            Row(
              spacing: Space.sm,
              children: <Widget>[
                AppButton(
                  label: 'Sample JWT',
                  compact: true,
                  type: AppButtonType.secondary,
                  onPressed: () => _jwtCtrl.text = DevToolsLogic.sampleJwt,
                ),
                AppButton(
                  label: 'Clear',
                  compact: true,
                  type: AppButtonType.outlined,
                  onPressed: _jwtCtrl.text.isEmpty ? null : _jwtCtrl.clear,
                ),
              ],
            ),
            if (!res.valid)
              AppCard(
                danger: true,
                child: Text(
                  res.error!,
                  style: AppType.bodyMedium.copyWith(color: c.onDangerContainer),
                ),
              )
            else ...<Widget>[
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: <Widget>[
                  if (res.algorithm != null)
                    PillChip(label: 'ALG ${res.algorithm}', selected: true),
                  if (res.tokenType != null)
                    PillChip(label: res.tokenType!),
                  if (res.isExpired != null)
                    PillChip(
                      label: res.isExpired! ? 'Expired' : 'Active expiry',
                      selected: !res.isExpired!,
                    ),
                ],
              ),
              SectionHeader(
                label: 'Header',
                trailing: AppButton(
                  label: 'Copy',
                  compact: true,
                  type: AppButtonType.text,
                  onPressed: () => _copy(res.headerJson, 'JWT header'),
                ),
              ),
              CodeBlock(
                source: res.headerJson,
                showLineNumbers: _jwtBeautify,
                compact: !_jwtBeautify,
                maxHeight: 240,
              ),
              SectionHeader(
                label: 'Payload',
                trailing: AppButton(
                  label: 'Copy',
                  compact: true,
                  type: AppButtonType.text,
                  onPressed: () => _copy(res.payloadJson, 'JWT payload'),
                ),
              ),
              CodeBlock(
                source: res.payloadJson,
                showLineNumbers: _jwtBeautify,
                compact: !_jwtBeautify,
                maxHeight: 360,
              ),
              if (res.issuedAt != null || res.expiresAt != null)
                RowGroup(
                  children: <Widget>[
                    if (res.issuedAt != null)
                      AppRow(
                        title: 'Issued at (iat)',
                        subtitle: '${res.issuedAt}',
                      ),
                    if (res.expiresAt != null)
                      AppRow(
                        title: 'Expires (exp)',
                        subtitle: '${res.expiresAt}',
                        subtitleColor: res.isExpired == true
                            ? c.danger
                            : c.success,
                      ),
                  ],
                ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildJsonTool(BuildContext context) {
    final AppColors c = context.colors;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _jsonCtrl,
      builder: (BuildContext context, TextEditingValue val, _) {
        final JsonFormatResult res = DevToolsLogic.formatJson(
          val.text,
          sortKeys: _jsonSortKeys,
          minify: _jsonMinify,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.md,
          children: <Widget>[
            LabelledField(
              label: 'Raw JSON',
              controller: _jsonCtrl,
              hint: '{"hello": "world"}',
              maxLines: 6,
              mono: true,
            ),
            RowGroup(
              children: <Widget>[
                SwitchRow(
                  label: 'Minify',
                  note: 'Compact syntax-colored output on one line',
                  value: _jsonMinify,
                  onChanged: (bool v) => setState(() => _jsonMinify = v),
                ),
                SwitchRow(
                  label: 'Sort keys',
                  note: 'Sort object properties A to Z',
                  value: _jsonSortKeys,
                  onChanged: (bool v) => setState(() => _jsonSortKeys = v),
                ),
              ],
            ),
            if (res.error != null)
              AppCard(
                danger: true,
                child: Text(
                  res.error!,
                  style: AppType.monoBody.copyWith(color: c.onDangerContainer),
                ),
              )
            else if (res.output.isNotEmpty) ...<Widget>[
              SectionHeader(
                label: _jsonMinify ? 'Minified output' : 'Formatted JSON',
                trailing: AppButton(
                  label: 'Copy',
                  compact: true,
                  type: AppButtonType.text,
                  onPressed: () => _copy(res.output, 'JSON'),
                ),
              ),
              CodeBlock(
                source: res.output,
                showLineNumbers: !_jsonMinify,
                compact: _jsonMinify,
                maxHeight: 380,
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildJsonCsvTool(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        SegmentedToggle<bool>(
          options: const <(bool, String)>[
            (true, 'JSON -> CSV'),
            (false, 'CSV -> JSON'),
          ],
          selected: _jsonToCsvMode,
          onChanged: (bool v) => setState(() => _jsonToCsvMode = v),
        ),
        LabelledField(
          label: _jsonToCsvMode ? 'JSON array or object' : 'CSV rows with header',
          controller: _csvInputCtrl,
          maxLines: 6,
          mono: true,
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _csvInputCtrl,
          builder: (BuildContext context, TextEditingValue val, _) {
            final JsonFormatResult res = _jsonToCsvMode
                ? DevToolsLogic.jsonToCsv(val.text)
                : DevToolsLogic.csvToJson(val.text);
            if (res.error != null) {
              return AppCard(
                danger: true,
                child: Text(
                  res.error!,
                  style: AppType.monoBody.copyWith(color: c.onDangerContainer),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.sm,
              children: <Widget>[
                SectionHeader(
                  label: _jsonToCsvMode ? 'CSV output' : 'JSON output',
                  trailing: AppButton(
                    label: 'Copy',
                    compact: true,
                    type: AppButtonType.text,
                    onPressed: () => _copy(res.output, 'Output'),
                  ),
                ),
                CodeBlock(
                  source: res.output,
                  showLineNumbers: true,
                  maxHeight: 360,
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildDiffTool(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        LabelledField(
          label: 'Original / Left',
          controller: _diffLeftCtrl,
          maxLines: 5,
          mono: true,
        ),
        LabelledField(
          label: 'Changed / Right',
          controller: _diffRightCtrl,
          maxLines: 5,
          mono: true,
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _diffLeftCtrl,
          builder: (BuildContext context, TextEditingValue l, _) =>
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _diffRightCtrl,
                builder: (BuildContext context, TextEditingValue r, _) {
                  final List<DiffLine> diff = DevToolsLogic.diffText(
                    l.text,
                    r.text,
                  );
                  return AppCard(
                    padding: const EdgeInsets.all(Space.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 2,
                      children: <Widget>[
                        for (final DiffLine line in diff)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Space.sm,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: line.kind == '+'
                                  ? c.successContainer.withValues(alpha: 0.7)
                                  : line.kind == '-'
                                  ? c.dangerContainer.withValues(alpha: 0.7)
                                  : Colors.transparent,
                              borderRadius: Radii.chipR,
                            ),
                            child: Text(
                              '${line.kind == '=' ? ' ' : line.kind} ${line.line}',
                              style: AppType.monoCode.copyWith(
                                color: line.kind == '+'
                                    ? c.onSuccessContainer
                                    : line.kind == '-'
                                    ? c.onDangerContainer
                                    : c.onSurface,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
        ),
      ],
    );
  }

  Widget _buildUrlParserTool(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        LabelledField(
          label: 'URL to parse',
          controller: _urlParseCtrl,
          maxLines: 3,
          mono: true,
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _urlParseCtrl,
          builder: (BuildContext context, TextEditingValue val, _) {
            final ParsedUrlInfo info = DevToolsLogic.parseUrl(val.text);
            if (!info.valid) {
              return AppCard(
                danger: true,
                child: Text(
                  info.error!,
                  style: AppType.bodyMedium.copyWith(color: c.onDangerContainer),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.md,
              children: <Widget>[
                RowGroup(
                  children: <Widget>[
                    AppRow(
                      title: 'Protocol / Scheme',
                      subtitle: info.scheme,
                      onTap: () => _copy(info.scheme, 'Scheme'),
                    ),
                    AppRow(
                      title: 'Host',
                      subtitle: info.host,
                      onTap: () => _copy(info.host, 'Host'),
                    ),
                    if (info.port.isNotEmpty)
                      AppRow(
                        title: 'Port',
                        subtitle: info.port,
                        onTap: () => _copy(info.port, 'Port'),
                      ),
                    AppRow(
                      title: 'Path',
                      subtitle: info.path,
                      onTap: () => _copy(info.path, 'Path'),
                    ),
                    if (info.fragment.isNotEmpty)
                      AppRow(
                        title: 'Fragment',
                        subtitle: info.fragment,
                        onTap: () => _copy(info.fragment, 'Fragment'),
                      ),
                  ],
                ),
                if (info.queryParams.isNotEmpty) ...<Widget>[
                  SectionHeader(
                    label: 'Query parameters · ${info.queryParams.length}',
                    trailing: AppButton(
                      label: 'Copy JSON',
                      compact: true,
                      type: AppButtonType.text,
                      onPressed: () => _copy(info.paramsJson, 'Query JSON'),
                    ),
                  ),
                  CodeBlock(
                    source: info.paramsJson,
                    showLineNumbers: true,
                    maxHeight: 240,
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildHttpStatusTool(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        SearchField(
          controller: _statusFilterCtrl,
          hint: 'Filter code or reason (e.g. 429, redirect)',
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _statusFilterCtrl,
          builder: (BuildContext context, TextEditingValue q, _) {
            final String needle = q.text.trim().toLowerCase();
            final List<HttpStatusEntry> entries = DevToolsLogic.httpStatuses
                .where(
                  (HttpStatusEntry s) =>
                      needle.isEmpty ||
                      '${s.code}'.contains(needle) ||
                      s.title.toLowerCase().contains(needle) ||
                      s.summary.toLowerCase().contains(needle),
                )
                .toList(growable: false);
            return RowGroup(
              children: <Widget>[
                for (final HttpStatusEntry s in entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.lg,
                      vertical: Space.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: Space.xs,
                      children: <Widget>[
                        StatusChip(status: s.code, reasonPhrase: s.title),
                        Text(
                          s.summary,
                          style: AppType.bodyMedium.copyWith(color: c.onSurface),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildMimeTypesTool(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        SearchField(
          controller: _mimeFilterCtrl,
          hint: 'Search MIME or extension (.json, multipart, sse)',
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _mimeFilterCtrl,
          builder: (BuildContext context, TextEditingValue q, _) {
            final String needle = q.text.trim().toLowerCase();
            final List<MimeTypeEntry> list = DevToolsLogic.mimeTypes
                .where(
                  (MimeTypeEntry m) =>
                      needle.isEmpty ||
                      m.mime.toLowerCase().contains(needle) ||
                      m.extensions.toLowerCase().contains(needle) ||
                      m.summary.toLowerCase().contains(needle),
                )
                .toList(growable: false);
            return RowGroup(
              children: <Widget>[
                for (final MimeTypeEntry m in list)
                  AppRow(
                    title: m.mime,
                    subtitle: '${m.extensions} · ${m.summary}',
                    minHeight: 72,
                    onTap: () => _copy(m.mime, 'Content-Type'),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildCidrTool(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        LabelledField(
          label: 'IPv4 CIDR block',
          controller: _cidrCtrl,
          hint: '192.168.1.0/24',
          mono: true,
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _cidrCtrl,
          builder: (BuildContext context, TextEditingValue val, _) {
            final CidrInfo info = DevToolsLogic.parseCidr(val.text);
            if (!info.valid) {
              return AppCard(
                danger: true,
                child: Text(
                  info.error!,
                  style: AppType.bodyMedium.copyWith(color: c.onDangerContainer),
                ),
              );
            }
            return RowGroup(
              children: <Widget>[
                AppRow(
                  title: 'Normalized CIDR',
                  subtitle: info.cidr,
                  onTap: () => _copy(info.cidr, 'CIDR'),
                ),
                AppRow(
                  title: 'Subnet mask',
                  subtitle: info.subnetMask,
                  onTap: () => _copy(info.subnetMask, 'Subnet mask'),
                ),
                AppRow(
                  title: 'Usable hosts',
                  subtitle: '${info.usableHosts} (${info.firstHost} -> ${info.lastHost})',
                  onTap: () => _copy('${info.firstHost} - ${info.lastHost}', 'Host range'),
                ),
                AppRow(
                  title: 'Broadcast address',
                  subtitle: info.broadcastAddress,
                  onTap: () => _copy(info.broadcastAddress, 'Broadcast'),
                ),
                AppRow(
                  title: 'Wildcard mask',
                  subtitle: info.wildcardMask,
                  onTap: () => _copy(info.wildcardMask, 'Wildcard'),
                ),
                AppRow(
                  title: 'Binary mask',
                  subtitle: info.binaryMask,
                  onTap: () => _copy(info.binaryMask, 'Binary mask'),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildCodecTool(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        SegmentedToggle<bool>(
          options: const <(bool, String)>[
            (true, 'Base64'),
            (false, 'URL codec'),
          ],
          selected: _codecBase64Mode,
          onChanged: (bool v) => setState(() => _codecBase64Mode = v),
        ),
        SegmentedToggle<bool>(
          compact: true,
          options: const <(bool, String)>[
            (true, 'Encode'),
            (false, 'Decode'),
          ],
          selected: _codecEncodeDirection,
          onChanged: (bool v) => setState(() => _codecEncodeDirection = v),
        ),
        if (_codecBase64Mode)
          RowGroup(
            children: <Widget>[
              SwitchRow(
                label: 'URL-safe alphabet',
                note: 'Uses - and _ instead of + and /',
                value: _codecUrlSafe,
                onChanged: (bool v) => setState(() => _codecUrlSafe = v),
              ),
            ],
          ),
        LabelledField(
          label: 'Input text',
          controller: _codecCtrl,
          maxLines: 4,
          mono: true,
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _codecCtrl,
          builder: (BuildContext context, TextEditingValue val, _) {
            String output = '';
            String? error;
            try {
              if (_codecBase64Mode) {
                output = _codecEncodeDirection
                    ? DevToolsLogic.encodeBase64(val.text, urlSafe: _codecUrlSafe)
                    : DevToolsLogic.decodeBase64(val.text, urlSafe: _codecUrlSafe);
              } else {
                output = _codecEncodeDirection
                    ? DevToolsLogic.encodeUrl(val.text)
                    : DevToolsLogic.decodeUrl(val.text);
              }
            } catch (e) {
              error = 'Invalid encoded input: $e';
            }
            if (error != null) {
              return AppCard(
                danger: true,
                child: Text(
                  error,
                  style: AppType.bodyMedium.copyWith(color: c.onDangerContainer),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.sm,
              children: <Widget>[
                SectionHeader(
                  label: 'Result',
                  trailing: AppButton(
                    label: 'Copy',
                    compact: true,
                    type: AppButtonType.text,
                    onPressed: () => _copy(output, 'Encoded output'),
                  ),
                ),
                AppCard(
                  child: SelectableText(
                    output,
                    style: AppType.monoCode.copyWith(color: c.onSurface),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildHtmlEntitiesTool(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        SegmentedToggle<bool>(
          options: const <(bool, String)>[
            (true, 'Escape HTML'),
            (false, 'Unescape HTML'),
          ],
          selected: _htmlEncode,
          onChanged: (bool v) => setState(() => _htmlEncode = v),
        ),
        LabelledField(
          label: 'Input text',
          controller: _htmlCtrl,
          maxLines: 4,
          mono: true,
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _htmlCtrl,
          builder: (BuildContext context, TextEditingValue val, _) {
            final String out = _htmlEncode
                ? DevToolsLogic.encodeHtmlEntities(val.text)
                : DevToolsLogic.decodeHtmlEntities(val.text);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.sm,
              children: <Widget>[
                SectionHeader(
                  label: 'Result',
                  trailing: AppButton(
                    label: 'Copy',
                    compact: true,
                    type: AppButtonType.text,
                    onPressed: () => _copy(out, 'HTML output'),
                  ),
                ),
                AppCard(
                  child: SelectableText(
                    out,
                    style: AppType.monoCode.copyWith(color: c.onSurface),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildTimestampTool(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        LabelledField(
          label: 'Unix timestamp or ISO-8601 date',
          controller: _tsCtrl,
          hint: '1759296000 or 2026-10-01T10:00:00Z',
          mono: true,
          trailing: AppIconButton(
            icon: Icons.today_rounded,
            semanticLabel: 'Use current timestamp',
            filled: false,
            onPressed: () => _tsCtrl.text =
                '${DateTime.now().millisecondsSinceEpoch ~/ 1000}',
          ),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _tsCtrl,
          builder: (BuildContext context, TextEditingValue val, _) {
            final TimestampInfo? info = DevToolsLogic.parseEpochOrIso(val.text);
            if (info == null) {
              return AppCard(
                child: Text(
                  'Enter Unix seconds, milliseconds, or an ISO-8601 string.',
                  style: AppType.bodyMedium.copyWith(color: c.onSurfaceVariant),
                ),
              );
            }
            return RowGroup(
              children: <Widget>[
                AppRow(
                  title: 'Unix seconds',
                  subtitle: '${info.seconds}',
                  onTap: () => _copy('${info.seconds}', 'Seconds'),
                ),
                AppRow(
                  title: 'Unix milliseconds',
                  subtitle: '${info.milliseconds}',
                  onTap: () => _copy('${info.milliseconds}', 'Milliseconds'),
                ),
                AppRow(
                  title: 'UTC ISO-8601',
                  subtitle: info.utcIso,
                  onTap: () => _copy(info.utcIso, 'ISO date'),
                ),
                AppRow(
                  title: 'Local time',
                  subtitle: '${info.localDisplay} (${info.relative})',
                  onTap: () => _copy(info.localDisplay, 'Local timestamp'),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildBaseConverterTool(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: <Widget>[
            for (final (int radix, String name) in const <(int, String)>[
              (2, 'Binary (2)'),
              (8, 'Octal (8)'),
              (10, 'Decimal (10)'),
              (16, 'Hex (16)'),
              (36, 'Base36'),
            ])
              PillChip(
                label: name,
                selected: _inputRadix == radix,
                onTap: () => setState(() => _inputRadix = radix),
              ),
          ],
        ),
        LabelledField(
          label: 'Input integer (base $_inputRadix)',
          controller: _baseInputCtrl,
          mono: true,
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _baseInputCtrl,
          builder: (BuildContext context, TextEditingValue val, _) {
            final BigInt? n = BigInt.tryParse(val.text.trim(), radix: _inputRadix);
            if (n == null) {
              return AppCard(
                danger: true,
                child: Text(
                  'Not a valid base-$_inputRadix integer.',
                  style: AppType.bodyMedium.copyWith(color: c.onDangerContainer),
                ),
              );
            }
            return RowGroup(
              children: <Widget>[
                AppRow(
                  title: 'Binary (base 2)',
                  subtitle: n.toRadixString(2),
                  onTap: () => _copy(n.toRadixString(2), 'Binary'),
                ),
                AppRow(
                  title: 'Octal (base 8)',
                  subtitle: n.toRadixString(8),
                  onTap: () => _copy(n.toRadixString(8), 'Octal'),
                ),
                AppRow(
                  title: 'Decimal (base 10)',
                  subtitle: n.toRadixString(10),
                  onTap: () => _copy(n.toRadixString(10), 'Decimal'),
                ),
                AppRow(
                  title: 'Hexadecimal (base 16)',
                  subtitle: n.toRadixString(16).toUpperCase(),
                  onTap: () => _copy(n.toRadixString(16).toUpperCase(), 'Hex'),
                ),
                AppRow(
                  title: 'Base 36',
                  subtitle: n.toRadixString(36).toUpperCase(),
                  onTap: () => _copy(n.toRadixString(36).toUpperCase(), 'Base36'),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildColorConverterTool(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        LabelledField(
          label: 'Color (HEX, rgb(), hsl())',
          controller: _colorCtrl,
          hint: '#3B82F6 or rgb(59, 130, 246)',
          mono: true,
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _colorCtrl,
          builder: (BuildContext context, TextEditingValue val, _) {
            final ColorConversionResult res = DevToolsLogic.parseColor(val.text);
            if (!res.valid) {
              return AppCard(
                danger: true,
                child: Text(
                  res.error!,
                  style: AppType.bodyMedium.copyWith(color: c.onDangerContainer),
                ),
              );
            }
            final String asJson = const JsonEncoder.withIndent('  ').convert(
              <String, String>{
                'hex': res.hex,
                'hexAlpha': res.hexAlpha,
                'rgb': res.rgb,
                'rgba': res.rgba,
                'hsl': res.hsl,
              },
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.md,
              children: <Widget>[
                Container(
                  height: 64,
                  decoration: BoxDecoration(
                    color: Color(res.argb),
                    borderRadius: Radii.cardR,
                    border: Border.all(color: c.outline),
                  ),
                ),
                RowGroup(
                  children: <Widget>[
                    AppRow(
                      title: 'HEX',
                      subtitle: res.hex,
                      onTap: () => _copy(res.hex, 'HEX'),
                    ),
                    AppRow(
                      title: 'RGB',
                      subtitle: res.rgb,
                      onTap: () => _copy(res.rgb, 'RGB'),
                    ),
                    AppRow(
                      title: 'HSL',
                      subtitle: res.hsl,
                      onTap: () => _copy(res.hsl, 'HSL'),
                    ),
                  ],
                ),
                CodeBlock(source: asJson, showLineNumbers: false),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildHashTool(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        LabelledField(
          label: 'Input message',
          controller: _hashCtrl,
          maxLines: 3,
          mono: true,
        ),
        LabelledField(
          label: 'HMAC-SHA256 secret key',
          controller: _hmacKeyCtrl,
          mono: true,
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _hashCtrl,
          builder: (BuildContext context, TextEditingValue msg, _) =>
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _hmacKeyCtrl,
                builder: (BuildContext context, TextEditingValue key, _) {
                  final String md5 = CryptoHash.md5Hex(msg.text);
                  final String sha1 = CryptoHash.sha1Hex(msg.text);
                  final String sha256 = CryptoHash.sha256Hex(msg.text);
                  final String hmac = CryptoHash.hmacSha256Hex(
                    key.text,
                    msg.text,
                  );
                  return RowGroup(
                    children: <Widget>[
                      AppRow(
                        title: 'SHA-256',
                        subtitle: sha256,
                        onTap: () => _copy(sha256, 'SHA-256'),
                      ),
                      AppRow(
                        title: 'HMAC-SHA256',
                        subtitle: hmac,
                        onTap: () => _copy(hmac, 'HMAC-SHA256'),
                      ),
                      AppRow(
                        title: 'SHA-1',
                        subtitle: sha1,
                        onTap: () => _copy(sha1, 'SHA-1'),
                      ),
                      AppRow(
                        title: 'MD5',
                        subtitle: md5,
                        onTap: () => _copy(md5, 'MD5'),
                      ),
                    ],
                  );
                },
              ),
        ),
      ],
    );
  }

  Widget _buildTokenGenTool(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        SectionHeader(
          label: 'Generated IDs & tokens',
          trailing: AppButton(
            label: 'Regenerate',
            compact: true,
            type: AppButtonType.text,
            onPressed: () => setState(() {
              _uuids
                ..clear()
                ..add(DevToolsLogic.generateUuidV4())
                ..add(DevToolsLogic.generateUuidV4());
              _ulid = DevToolsLogic.generateUlid();
              _generatedToken = DevToolsLogic.generateToken();
            }),
          ),
        ),
        RowGroup(
          children: <Widget>[
            for (final String id in _uuids)
              AppRow(
                title: 'UUID v4',
                subtitle: id,
                onTap: () => _copy(id, 'UUID'),
              ),
            AppRow(
              title: 'ULID',
              subtitle: _ulid,
              onTap: () => _copy(_ulid, 'ULID'),
            ),
            AppRow(
              title: '32-char URL-safe secret',
              subtitle: _generatedToken,
              onTap: () => _copy(_generatedToken, 'Token'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBasicAuthTool(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        LabelledField(label: 'Username', controller: _basicUserCtrl),
        LabelledField(label: 'Password', controller: _basicPassCtrl),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _basicUserCtrl,
          builder: (BuildContext context, TextEditingValue u, _) =>
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _basicPassCtrl,
                builder: (BuildContext context, TextEditingValue p, _) {
                  final String header = DevToolsLogic.buildBasicAuth(
                    u.text,
                    p.text,
                  );
                  return RowGroup(
                    children: <Widget>[
                      AppRow(
                        title: 'Authorization',
                        subtitle: header,
                        onTap: () => _copy(header, 'Authorization header'),
                      ),
                    ],
                  );
                },
              ),
        ),
      ],
    );
  }

  Widget _buildRegexTool(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        LabelledField(
          label: 'Pattern',
          controller: _regexPatternCtrl,
          mono: true,
        ),
        LabelledField(
          label: 'Test input',
          controller: _regexInputCtrl,
          maxLines: 4,
          mono: true,
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _regexPatternCtrl,
          builder: (BuildContext context, TextEditingValue p, _) =>
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _regexInputCtrl,
                builder: (BuildContext context, TextEditingValue t, _) {
                  final RegexEvalResult res = DevToolsLogic.evaluateRegex(
                    p.text,
                    t.text,
                  );
                  if (res.error != null) {
                    return AppCard(
                      danger: true,
                      child: Text(
                        res.error!,
                        style: AppType.monoBody.copyWith(
                          color: c.onDangerContainer,
                        ),
                      ),
                    );
                  }
                  if (res.matches.isEmpty) {
                    return AppCard(
                      child: Text(
                        'No matches.',
                        style: AppType.bodyMedium.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    );
                  }
                  return RowGroup(
                    children: <Widget>[
                      for (final RegexMatchInfo m in res.matches.take(15))
                        AppRow(
                          title: m.text,
                          subtitle: m.groups.isEmpty
                              ? 'Span ${m.start}..${m.end}'
                              : 'Groups: ${m.groups.join(', ')}',
                          onTap: () => _copy(m.text, 'Match'),
                        ),
                    ],
                  );
                },
              ),
        ),
      ],
    );
  }

  Widget _buildCaseTool(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        LabelledField(
          label: 'Input identifier or sentence',
          controller: _caseCtrl,
          maxLines: 3,
          mono: true,
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _caseCtrl,
          builder: (BuildContext context, TextEditingValue val, _) {
            final Map<String, String> map = DevToolsLogic.convertCases(val.text);
            final String text = val.text;
            final int bytes = utf8.encode(text).length;
            final int lines = text.isEmpty ? 0 : text.split('\n').length;
            final int words = text.trim().isEmpty
                ? 0
                : text.trim().split(RegExp(r'\s+')).length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.md,
              children: <Widget>[
                RowGroup(
                  children: <Widget>[
                    AppRow(
                      title: 'Statistics',
                      subtitle:
                          '${text.length} chars · $words words · $lines lines · $bytes bytes',
                    ),
                  ],
                ),
                if (map.isNotEmpty)
                  RowGroup(
                    children: <Widget>[
                      for (final MapEntry<String, String> e in map.entries)
                        AppRow(
                          title: e.key,
                          subtitle: e.value,
                          onTap: () => _copy(e.value, e.key),
                        ),
                    ],
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildCronTool(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        LabelledField(
          label: '5-field cron expression',
          controller: _cronCtrl,
          hint: '*/15 * * * *',
          mono: true,
        ),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: <Widget>[
            for (final String preset in const <String>[
              '* * * * *',
              '*/15 * * * *',
              '0 0 * * *',
              '0 9 * * 1-5',
            ])
              PillChip(
                label: preset,
                onTap: () => _cronCtrl.text = preset,
              ),
          ],
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _cronCtrl,
          builder: (BuildContext context, TextEditingValue val, _) => RowGroup(
            children: <Widget>[
              AppRow(
                title: 'Schedule summary',
                subtitle: DevToolsLogic.explainCron(val.text),
                minHeight: 72,
                onTap: () => _copy(val.text.trim(), 'Cron expression'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildChmodTool(BuildContext context) {
    String triad(int bits) =>
        '${(bits & 4) != 0 ? 'r' : '-'}'
        '${(bits & 2) != 0 ? 'w' : '-'}'
        '${(bits & 1) != 0 ? 'x' : '-'}';
    final String octal = '$_ownerPerm$_groupPerm$_publicPerm';
    final String symbolic =
        '-${triad(_ownerPerm)}${triad(_groupPerm)}${triad(_publicPerm)}';

    Widget groupRow(String name, int bits, ValueChanged<int> onChanged) => Row(
      children: <Widget>[
        Expanded(
          child: Text(
            name,
            style: AppType.titleMedium.copyWith(color: context.colors.onSurface),
          ),
        ),
        for (final (int bit, String label) in const <(int, String)>[
          (4, 'R'),
          (2, 'W'),
          (1, 'X'),
        ]) ...<Widget>[
          PillChip(
            label: label,
            selected: (bits & bit) != 0,
            onTap: () => onChanged(bits ^ bit),
          ),
          const SizedBox(width: Space.xs),
        ],
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        RowGroup(
          children: <Widget>[
            AppRow(
              title: 'Octal permission',
              subtitle: octal,
              onTap: () => _copy(octal, 'Chmod octal'),
            ),
            AppRow(
              title: 'Symbolic',
              subtitle: symbolic,
              onTap: () => _copy(symbolic, 'Chmod symbolic'),
            ),
          ],
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.md,
            children: <Widget>[
              groupRow('Owner', _ownerPerm, (int v) => setState(() => _ownerPerm = v)),
              groupRow('Group', _groupPerm, (int v) => setState(() => _groupPerm = v)),
              groupRow('Public', _publicPerm, (int v) => setState(() => _publicPerm = v)),
            ],
          ),
        ),
      ],
    );
  }
}
