import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/motion/motion.dart';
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
import '../../core/widgets/fields.dart';
import '../../core/widgets/section_header.dart';
import 'crypto_hash.dart';
import 'dev_tools_logic.dart';

enum DevTool {
  jwt('JWT Decoder', Icons.key_rounded),
  json('JSON Format', Icons.data_object_rounded),
  encoding('Base64 & URL', Icons.swap_horiz_rounded),
  timestamp('Timestamps', Icons.schedule_rounded),
  hash('Hash & HMAC', Icons.fingerprint_rounded),
  authGen('UUID & Basic', Icons.password_rounded),
  regex('Regex & HTTP', Icons.rule_rounded);

  const DevTool(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Offline developer utilities inspired by `it-tools.tech`, featuring JWT
/// inspection with a Beautify JSON toggle, JSON validation, codecs, hashing,
/// timestamps, UUID/Auth generation, regex testing, and HTTP status lookup.
class DevToolsScreen extends StatefulWidget {
  const DevToolsScreen({this.initialTool = DevTool.jwt, super.key});

  final DevTool initialTool;

  @override
  State<DevToolsScreen> createState() => _DevToolsScreenState();
}

class _DevToolsScreenState extends State<DevToolsScreen> {
  late DevTool _tool = widget.initialTool;

  // JWT state
  final TextEditingController _jwtCtrl = TextEditingController(
    text: DevToolsLogic.sampleJwt,
  );
  bool _jwtBeautify = true;

  // JSON formatter state
  final TextEditingController _jsonCtrl = TextEditingController(
    text: DevToolsLogic.sampleJson,
  );
  bool _jsonSortKeys = false;
  bool _jsonMinify = false;

  // Base64 / URL codec state
  final TextEditingController _codecCtrl = TextEditingController(
    text: 'hello=postpurush&method=QUERY',
  );
  bool _codecBase64Mode = true;
  bool _codecUrlSafe = false;
  bool _codecEncodeDirection = true;

  // Timestamp state
  final TextEditingController _tsCtrl = TextEditingController(
    text: '${DateTime.now().millisecondsSinceEpoch ~/ 1000}',
  );

  // Hash / HMAC state
  final TextEditingController _hashCtrl = TextEditingController(
    text: 'postpurush',
  );
  final TextEditingController _hmacKeyCtrl = TextEditingController(
    text: 'secret-key',
  );

  // UUID / Basic Auth state
  final List<String> _uuids = <String>[
    DevToolsLogic.generateUuidV4(),
    DevToolsLogic.generateUuidV4(),
  ];
  final TextEditingController _basicUserCtrl = TextEditingController(
    text: 'api-user',
  );
  final TextEditingController _basicPassCtrl = TextEditingController(
    text: 'hunter2',
  );
  String _generatedToken = DevToolsLogic.generateToken();

  // Regex & HTTP Status state
  final TextEditingController _regexPatternCtrl = TextEditingController(
    text: r'"(\w+)":\s*(\d+|true|false)',
  );
  final TextEditingController _regexInputCtrl = TextEditingController(
    text: DevToolsLogic.sampleJson,
  );
  final TextEditingController _statusFilterCtrl = TextEditingController();

  @override
  void dispose() {
    _jwtCtrl.dispose();
    _jsonCtrl.dispose();
    _codecCtrl.dispose();
    _tsCtrl.dispose();
    _hashCtrl.dispose();
    _hmacKeyCtrl.dispose();
    _basicUserCtrl.dispose();
    _basicPassCtrl.dispose();
    _regexPatternCtrl.dispose();
    _regexInputCtrl.dispose();
    _statusFilterCtrl.dispose();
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
      title: 'Dev tools',
      subtitle: 'Offline Swiss army knife',
      children: <Widget>[
        Wrap(
          spacing: Space.sm,
          runSpacing: PillChip.runSpacing,
          children: <Widget>[
            for (final DevTool t in DevTool.values)
              PillChip(
                label: t.label,
                icon: t.icon,
                selected: _tool == t,
                onTap: () => setState(() => _tool = t),
              ),
          ],
        ),
        const SizedBox(height: Space.section),
        AnimatedSwitcher(
          duration: Motion.of(context, Motion.fxFast),
          switchInCurve: Motion.curveEffects,
          switchOutCurve: Motion.curveEffects,
          child: KeyedSubtree(
            key: ValueKey<DevTool>(_tool),
            child: switch (_tool) {
              DevTool.jwt => _buildJwtTool(context),
              DevTool.json => _buildJsonTool(context),
              DevTool.encoding => _buildCodecTool(context),
              DevTool.timestamp => _buildTimestampTool(context),
              DevTool.hash => _buildHashTool(context),
              DevTool.authGen => _buildAuthGenTool(context),
              DevTool.regex => _buildRegexAndHttpTool(context),
            },
          ),
        ),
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
                      ? 'Formatted with 2-space indent'
                      : 'Compact single-line output',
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
              AppCard(
                child: SelectableText(
                  res.headerJson,
                  style: AppType.monoCode.copyWith(color: c.onSurface),
                ),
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
              AppCard(
                child: SelectableText(
                  res.payloadJson,
                  style: AppType.monoCode.copyWith(color: c.onSurface),
                ),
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
                  note: 'Strip whitespace into one line',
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
              AppCard(
                child: SelectableText(
                  res.output,
                  style: AppType.monoCode.copyWith(color: c.onSurface),
                ),
              ),
            ],
          ],
        );
      },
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

  Widget _buildAuthGenTool(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        SectionHeader(
          label: 'UUID v4 & API tokens',
          trailing: AppButton(
            label: 'Regenerate',
            compact: true,
            type: AppButtonType.text,
            onPressed: () => setState(() {
              _uuids
                ..clear()
                ..add(DevToolsLogic.generateUuidV4())
                ..add(DevToolsLogic.generateUuidV4());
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
              title: '32-char URL-safe secret',
              subtitle: _generatedToken,
              onTap: () => _copy(_generatedToken, 'Token'),
            ),
          ],
        ),
        const SizedBox(height: Space.sm),
        const SectionHeader(label: 'Basic auth header builder'),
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

  Widget _buildRegexAndHttpTool(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: <Widget>[
        const SectionHeader(label: 'Regex tester'),
        LabelledField(
          label: 'Pattern',
          controller: _regexPatternCtrl,
          mono: true,
        ),
        LabelledField(
          label: 'Test input',
          controller: _regexInputCtrl,
          maxLines: 3,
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
                      for (final RegexMatchInfo m in res.matches.take(12))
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
        const SizedBox(height: Space.sm),
        const SectionHeader(label: 'HTTP status reference'),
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
                        StatusChip(
                          status: s.code,
                          reasonPhrase: s.title,
                        ),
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
}
