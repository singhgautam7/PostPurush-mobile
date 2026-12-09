import 'dart:convert';
import 'dart:math' as math;

/// Pure-Dart offline utilities powering the Dev Tools toolbox (inspired by
/// it-tools.tech).
class JwtDecodeResult {
  const JwtDecodeResult({
    required this.headerJson,
    required this.payloadJson,
    required this.signature,
    this.algorithm,
    this.tokenType,
    this.issuedAt,
    this.expiresAt,
    this.subject,
    this.error,
  });

  final String headerJson;
  final String payloadJson;
  final String signature;
  final String? algorithm;
  final String? tokenType;
  final DateTime? issuedAt;
  final DateTime? expiresAt;
  final String? subject;
  final String? error;

  bool get valid => error == null;

  bool? get isExpired {
    final DateTime? exp = expiresAt;
    if (exp == null) return null;
    return DateTime.now().isAfter(exp);
  }
}

class JsonFormatResult {
  const JsonFormatResult({required this.output, this.error});

  final String output;
  final String? error;

  bool get valid => error == null;
}

class TimestampInfo {
  const TimestampInfo({
    required this.seconds,
    required this.milliseconds,
    required this.utcIso,
    required this.localDisplay,
    required this.relative,
  });

  final int seconds;
  final int milliseconds;
  final String utcIso;
  final String localDisplay;
  final String relative;
}

class RegexEvalResult {
  const RegexEvalResult({
    required this.matches,
    this.error,
  });

  final List<RegexMatchInfo> matches;
  final String? error;
}

class RegexMatchInfo {
  const RegexMatchInfo({
    required this.text,
    required this.start,
    required this.end,
    required this.groups,
  });

  final String text;
  final int start;
  final int end;
  final List<String?> groups;
}

class HttpStatusEntry {
  const HttpStatusEntry(this.code, this.title, this.summary);

  final int code;
  final String title;
  final String summary;
}

class MimeTypeEntry {
  const MimeTypeEntry(this.mime, this.extensions, this.summary);

  final String mime;
  final String extensions;
  final String summary;
}

class ParsedUrlInfo {
  const ParsedUrlInfo({
    required this.scheme,
    required this.userInfo,
    required this.host,
    required this.port,
    required this.path,
    required this.fragment,
    required this.queryParams,
    required this.paramsJson,
    this.error,
  });

  final String scheme;
  final String userInfo;
  final String host;
  final String port;
  final String path;
  final String fragment;
  final List<(String, String)> queryParams;
  final String paramsJson;
  final String? error;

  bool get valid => error == null;
}

class ColorConversionResult {
  const ColorConversionResult({
    required this.argb,
    required this.hex,
    required this.hexAlpha,
    required this.rgb,
    required this.rgba,
    required this.hsl,
    this.error,
  });

  final int argb;
  final String hex;
  final String hexAlpha;
  final String rgb;
  final String rgba;
  final String hsl;
  final String? error;

  bool get valid => error == null;
}

class CidrInfo {
  const CidrInfo({
    required this.cidr,
    required this.networkAddress,
    required this.broadcastAddress,
    required this.subnetMask,
    required this.wildcardMask,
    required this.firstHost,
    required this.lastHost,
    required this.totalAddresses,
    required this.usableHosts,
    required this.binaryMask,
    this.error,
  });

  final String cidr;
  final String networkAddress;
  final String broadcastAddress;
  final String subnetMask;
  final String wildcardMask;
  final String firstHost;
  final String lastHost;
  final int totalAddresses;
  final int usableHosts;
  final String binaryMask;
  final String? error;

  bool get valid => error == null;
}

class DiffLine {
  const DiffLine(this.kind, this.line);

  /// `'='`, `'+'`, or `'-'`.
  final String kind;
  final String line;
}

abstract final class DevToolsLogic {
  static const String sampleJwt =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
      'eyJzdWIiOiJ1c3JfMDE5IiwibmFtZSI6IkdhdXRhbSIsInJvbGUiOiJhZG1pbiIsInNjb3BlcyI6WyJyZWFkOmFwaSIsIndyaXRlOmNvbGxlY3Rpb25zIl0sImlhdCI6MTc1OTI5NjAwMCwiZXhwIjoxODkxMDQwMDAwfQ.'
      'SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c';

  static const String sampleJson =
      '{"service":"postpurush","version":2,"features":["QUERY","Network","JWT"],"meta":{"localFirst":true,"telemetry":false}}';

  /// Decodes a JWT (with optional `'Bearer '` prefix stripped).
  static JwtDecodeResult decodeJwt(String raw, {bool beautifyJson = true}) {
    String token = raw.trim();
    if (token.isEmpty) {
      return const JwtDecodeResult(
        headerJson: '',
        payloadJson: '',
        signature: '',
        error: 'Paste a JWT above to inspect its header and claims.',
      );
    }
    if (token.toLowerCase().startsWith('bearer ')) {
      token = token.substring(7).trim();
    }
    final List<String> parts = token.split('.');
    if (parts.length != 3) {
      return const JwtDecodeResult(
        headerJson: '',
        payloadJson: '',
        signature: '',
        error: 'A JWT must have three dot-separated segments.',
      );
    }

    try {
      final String headerStr = _decodeBase64UrlUtf8(parts[0]);
      final String payloadStr = _decodeBase64UrlUtf8(parts[1]);
      final Object? headerObj = jsonDecode(headerStr);
      final Object? payloadObj = jsonDecode(payloadStr);
      final JsonEncoder encoder = beautifyJson
          ? const JsonEncoder.withIndent('  ')
          : const JsonEncoder();

      DateTime? fromClaim(Object? claim) {
        if (claim is num) {
          return DateTime.fromMillisecondsSinceEpoch(
            claim.round() * 1000,
            isUtc: true,
          ).toLocal();
        }
        return null;
      }

      String? strClaim(Map<Object?, Object?> map, String k) {
        final Object? v = map[k];
        return v == null ? null : '$v';
      }

      final Map<Object?, Object?> headerMap = headerObj is Map<Object?, Object?>
          ? headerObj
          : const <Object?, Object?>{};
      final Map<Object?, Object?> payloadMap =
          payloadObj is Map<Object?, Object?>
          ? payloadObj
          : const <Object?, Object?>{};

      return JwtDecodeResult(
        headerJson: encoder.convert(headerObj),
        payloadJson: encoder.convert(payloadObj),
        signature: parts[2],
        algorithm: strClaim(headerMap, 'alg'),
        tokenType: strClaim(headerMap, 'typ'),
        subject: strClaim(payloadMap, 'sub'),
        issuedAt: fromClaim(payloadMap['iat']),
        expiresAt: fromClaim(payloadMap['exp']),
      );
    } catch (e) {
      return JwtDecodeResult(
        headerJson: '',
        payloadJson: '',
        signature: parts.length > 2 ? parts[2] : '',
        error: 'Could not decode JWT JSON: $e',
      );
    }
  }

  static String _decodeBase64UrlUtf8(String segment) {
    final String normalized = base64Url.normalize(segment.trim());
    return utf8.decode(base64Url.decode(normalized));
  }

  static JsonFormatResult formatJson(
    String raw, {
    int indent = 2,
    bool sortKeys = false,
    bool minify = false,
  }) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return const JsonFormatResult(output: '');
    }
    try {
      Object? parsed = jsonDecode(trimmed);
      if (sortKeys) {
        parsed = _sortJson(parsed);
      }
      if (minify) {
        return JsonFormatResult(output: jsonEncode(parsed));
      }
      final String pad = ' ' * indent;
      return JsonFormatResult(
        output: JsonEncoder.withIndent(pad).convert(parsed),
      );
    } catch (e) {
      return JsonFormatResult(output: '', error: '$e');
    }
  }

  static Object? _sortJson(Object? value) {
    if (value is Map<String, Object?>) {
      final List<String> keys = value.keys.toList()..sort();
      return <String, Object?>{
        for (final String k in keys) k: _sortJson(value[k]),
      };
    }
    if (value is List<Object?>) {
      return <Object?>[for (final Object? item in value) _sortJson(item)];
    }
    return value;
  }

  static String encodeBase64(String raw, {bool urlSafe = false}) {
    final List<int> bytes = utf8.encode(raw);
    return urlSafe ? base64Url.encode(bytes) : base64.encode(bytes);
  }

  static String decodeBase64(String raw, {bool urlSafe = false}) {
    final String cleaned = raw.trim();
    if (cleaned.isEmpty) return '';
    if (urlSafe || cleaned.contains('-') || cleaned.contains('_')) {
      return utf8.decode(base64Url.decode(base64Url.normalize(cleaned)));
    }
    return utf8.decode(base64.decode(base64.normalize(cleaned)));
  }

  static String encodeUrl(String raw) => Uri.encodeComponent(raw);

  static String decodeUrl(String raw) => Uri.decodeComponent(raw);

  static String encodeHtmlEntities(String raw) => raw
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');

  static String decodeHtmlEntities(String raw) => raw
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&');

  static ParsedUrlInfo parseUrl(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return const ParsedUrlInfo(
        scheme: '',
        userInfo: '',
        host: '',
        port: '',
        path: '',
        fragment: '',
        queryParams: <(String, String)>[],
        paramsJson: '{}',
        error: 'Enter a URL to inspect its components and query parameters.',
      );
    }
    final String normalized = trimmed.contains('://')
        ? trimmed
        : 'https://$trimmed';
    final Uri? uri = Uri.tryParse(normalized);
    if (uri == null || uri.host.isEmpty) {
      return const ParsedUrlInfo(
        scheme: '',
        userInfo: '',
        host: '',
        port: '',
        path: '',
        fragment: '',
        queryParams: <(String, String)>[],
        paramsJson: '{}',
        error: 'Could not parse a valid URL.',
      );
    }
    final List<(String, String)> params = <(String, String)>[
      for (final MapEntry<String, List<String>> e
          in uri.queryParametersAll.entries)
        for (final String v in e.value) (e.key, v),
    ];
    final Map<String, Object?> map = <String, Object?>{
      for (final MapEntry<String, List<String>> e
          in uri.queryParametersAll.entries)
        e.key: e.value.length == 1 ? e.value.first : e.value,
    };
    return ParsedUrlInfo(
      scheme: uri.scheme,
      userInfo: uri.userInfo,
      host: uri.host,
      port: uri.hasPort ? '${uri.port}' : '',
      path: uri.path.isEmpty ? '/' : uri.path,
      fragment: uri.fragment,
      queryParams: params,
      paramsJson: const JsonEncoder.withIndent('  ').convert(map),
    );
  }

  static JsonFormatResult jsonToCsv(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) return const JsonFormatResult(output: '');
    try {
      final Object? decoded = jsonDecode(trimmed);
      final List<Object?> items = decoded is List<Object?>
          ? decoded
          : decoded is Map<String, Object?>
          ? <Object?>[decoded]
          : throw const FormatException('Expected a JSON array or object');
      if (items.isEmpty) return const JsonFormatResult(output: '');
      final List<String> headers = <String>[];
      final Set<String> seen = <String>{};
      final List<Map<String, Object?>> rows = <Map<String, Object?>>[];
      for (final Object? item in items) {
        if (item is! Map<String, Object?>) {
          throw const FormatException('Every row must be a JSON object');
        }
        rows.add(item);
        for (final String key in item.keys) {
          if (seen.add(key)) headers.add(key);
        }
      }
      String cell(Object? v) {
        if (v == null) return '';
        final String s = v is Map || v is List ? jsonEncode(v) : '$v';
        if (s.contains(',') || s.contains('"') || s.contains('\n')) {
          return '"${s.replaceAll('"', '""')}"';
        }
        return s;
      }

      final StringBuffer sb = StringBuffer()
        ..writeln(headers.map(cell).join(','));
      for (final Map<String, Object?> row in rows) {
        sb.writeln(headers.map((String h) => cell(row[h])).join(','));
      }
      return JsonFormatResult(output: sb.toString().trimRight());
    } catch (e) {
      return JsonFormatResult(output: '', error: '$e');
    }
  }

  static JsonFormatResult csvToJson(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) return const JsonFormatResult(output: '');
    try {
      final List<List<String>> table = _parseCsvRows(trimmed);
      if (table.isEmpty) return const JsonFormatResult(output: '[]');
      final List<String> headers = table.first;
      final List<Map<String, Object?>> out = <Map<String, Object?>>[];
      for (int i = 1; i < table.length; i++) {
        final List<String> cells = table[i];
        if (cells.length == 1 && cells.first.isEmpty) continue;
        final Map<String, Object?> obj = <String, Object?>{};
        for (int c = 0; c < headers.length; c++) {
          final String v = c < cells.length ? cells[c] : '';
          if (v == 'true') {
            obj[headers[c]] = true;
          } else if (v == 'false') {
            obj[headers[c]] = false;
          } else if (int.tryParse(v) != null) {
            obj[headers[c]] = int.parse(v);
          } else if (double.tryParse(v) != null) {
            obj[headers[c]] = double.parse(v);
          } else {
            obj[headers[c]] = v;
          }
        }
        out.add(obj);
      }
      return JsonFormatResult(
        output: const JsonEncoder.withIndent('  ').convert(out),
      );
    } catch (e) {
      return JsonFormatResult(output: '', error: '$e');
    }
  }

  static List<List<String>> _parseCsvRows(String input) {
    final List<List<String>> rows = <List<String>>[];
    List<String> current = <String>[];
    final StringBuffer field = StringBuffer();
    bool inQuotes = false;
    for (int i = 0; i < input.length; i++) {
      final String ch = input[i];
      if (inQuotes) {
        if (ch == '"' && i + 1 < input.length && input[i + 1] == '"') {
          field.write('"');
          i++;
        } else if (ch == '"') {
          inQuotes = false;
        } else {
          field.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == ',') {
          current.add(field.toString());
          field.clear();
        } else if (ch == '\r') {
          continue;
        } else if (ch == '\n') {
          current.add(field.toString());
          field.clear();
          rows.add(current);
          current = <String>[];
        } else {
          field.write(ch);
        }
      }
    }
    current.add(field.toString());
    rows.add(current);
    return rows;
  }

  static List<DiffLine> diffText(String left, String right) {
    final List<String> a = const LineSplitter().convert(left);
    final List<String> b = const LineSplitter().convert(right);
    final int m = a.length;
    final int n = b.length;
    final List<List<int>> dp = List<List<int>>.generate(
      m + 1,
      (_) => List<int>.filled(n + 1, 0),
    );
    for (int i = m - 1; i >= 0; i--) {
      for (int j = n - 1; j >= 0; j--) {
        dp[i][j] = a[i] == b[j]
            ? 1 + dp[i + 1][j + 1]
            : math.max(dp[i + 1][j], dp[i][j + 1]);
      }
    }
    final List<DiffLine> out = <DiffLine>[];
    int i = 0;
    int j = 0;
    while (i < m && j < n) {
      if (a[i] == b[j]) {
        out.add(DiffLine('=', a[i]));
        i++;
        j++;
      } else if (dp[i + 1][j] >= dp[i][j + 1]) {
        out.add(DiffLine('-', a[i]));
        i++;
      } else {
        out.add(DiffLine('+', b[j]));
        j++;
      }
    }
    while (i < m) {
      out.add(DiffLine('-', a[i++]));
    }
    while (j < n) {
      out.add(DiffLine('+', b[j++]));
    }
    return out;
  }

  static ColorConversionResult parseColor(String raw) {
    final String s = raw.trim();
    if (s.isEmpty) {
      return const ColorConversionResult(
        argb: 0xFF000000,
        hex: '',
        hexAlpha: '',
        rgb: '',
        rgba: '',
        hsl: '',
        error: 'Enter #hex, rgb(r, g, b), or hsl(h, s%, l%).',
      );
    }
    int r = 0;
    int g = 0;
    int b = 0;
    int a = 255;

    final RegExp hexRx = RegExp(r'^#?([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$');
    final RegExpMatch? hm = hexRx.firstMatch(s);
    final RegExp rgbRx = RegExp(
      r'^rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})(?:\s*,\s*([0-9.]+))?\s*\)$',
      caseSensitive: false,
    );
    final RegExpMatch? rm = rgbRx.firstMatch(s);
    final RegExp hslRx = RegExp(
      r'^hsla?\(\s*([0-9.]+)\s*,\s*([0-9.]+)%\s*,\s*([0-9.]+)%(?:\s*,\s*([0-9.]+))?\s*\)$',
      caseSensitive: false,
    );
    final RegExpMatch? sm = hslRx.firstMatch(s);

    if (hm != null) {
      String h = hm.group(1)!;
      if (h.length == 3) {
        h = '${h[0]}${h[0]}${h[1]}${h[1]}${h[2]}${h[2]}';
      }
      if (h.length == 6) {
        r = int.parse(h.substring(0, 2), radix: 16);
        g = int.parse(h.substring(2, 4), radix: 16);
        b = int.parse(h.substring(4, 6), radix: 16);
      } else {
        a = int.parse(h.substring(0, 2), radix: 16);
        r = int.parse(h.substring(2, 4), radix: 16);
        g = int.parse(h.substring(4, 6), radix: 16);
        b = int.parse(h.substring(6, 8), radix: 16);
      }
    } else if (rm != null) {
      r = int.parse(rm.group(1)!).clamp(0, 255);
      g = int.parse(rm.group(2)!).clamp(0, 255);
      b = int.parse(rm.group(3)!).clamp(0, 255);
      final String? alphaStr = rm.group(4);
      if (alphaStr != null) {
        final double af = (double.tryParse(alphaStr) ?? 1.0).clamp(0.0, 1.0);
        a = (af * 255).round();
      }
    } else if (sm != null) {
      final double h = (double.parse(sm.group(1)!) % 360) / 360;
      final double sat = (double.parse(sm.group(2)!) / 100).clamp(0.0, 1.0);
      final double lit = (double.parse(sm.group(3)!) / 100).clamp(0.0, 1.0);
      final (int rr, int gg, int bb) = _hslToRgb(h, sat, lit);
      r = rr;
      g = gg;
      b = bb;
      final String? alphaStr = sm.group(4);
      if (alphaStr != null) {
        final double af = (double.tryParse(alphaStr) ?? 1.0).clamp(0.0, 1.0);
        a = (af * 255).round();
      }
    } else {
      return const ColorConversionResult(
        argb: 0xFF000000,
        hex: '',
        hexAlpha: '',
        rgb: '',
        rgba: '',
        hsl: '',
        error: 'Unsupported format. Try #3B82F6, rgb(59, 130, 246), or hsl(217, 91%, 60%).',
      );
    }

    String hexByte(int v) => v.toRadixString(16).toUpperCase().padLeft(2, '0');
    final (int hh, int ss, int ll) = _rgbToHsl(r, g, b);
    final int argb = (a << 24) | (r << 16) | (g << 8) | b;
    final String alphaDec = (a / 255).toStringAsFixed(2);
    return ColorConversionResult(
      argb: argb,
      hex: '#${hexByte(r)}${hexByte(g)}${hexByte(b)}',
      hexAlpha: '#${hexByte(a)}${hexByte(r)}${hexByte(g)}${hexByte(b)}',
      rgb: 'rgb($r, $g, $b)',
      rgba: 'rgba($r, $g, $b, $alphaDec)',
      hsl: 'hsl($hh, $ss%, $ll%)',
    );
  }

  static (int, int, int) _rgbToHsl(int r, int g, int b) {
    final double rf = r / 255;
    final double gf = g / 255;
    final double bf = b / 255;
    final double maxV = math.max(rf, math.max(gf, bf));
    final double minV = math.min(rf, math.min(gf, bf));
    final double l = (maxV + minV) / 2;
    if (maxV == minV) return (0, 0, (l * 100).round());
    final double d = maxV - minV;
    final double s = l > 0.5 ? d / (2 - maxV - minV) : d / (maxV + minV);
    double h;
    if (maxV == rf) {
      h = (gf - bf) / d + (gf < bf ? 6 : 0);
    } else if (maxV == gf) {
      h = (bf - rf) / d + 2;
    } else {
      h = (rf - gf) / d + 4;
    }
    return ((h * 60).round() % 360, (s * 100).round(), (l * 100).round());
  }

  static (int, int, int) _hslToRgb(double h, double s, double l) {
    if (s == 0) {
      final int v = (l * 255).round();
      return (v, v, v);
    }
    double hue2rgb(double p, double q, double t) {
      var tt = t;
      if (tt < 0) tt += 1;
      if (tt > 1) tt -= 1;
      if (tt < 1 / 6) return p + (q - p) * 6 * tt;
      if (tt < 1 / 2) return q;
      if (tt < 2 / 3) return p + (q - p) * (2 / 3 - tt) * 6;
      return p;
    }

    final double q = l < 0.5 ? l * (1 + s) : l + s - l * s;
    final double p = 2 * l - q;
    return (
      (hue2rgb(p, q, h + 1 / 3) * 255).round().clamp(0, 255),
      (hue2rgb(p, q, h) * 255).round().clamp(0, 255),
      (hue2rgb(p, q, h - 1 / 3) * 255).round().clamp(0, 255),
    );
  }

  static CidrInfo parseCidr(String raw) {
    final String s = raw.trim();
    final List<String> parts = s.split('/');
    if (parts.length != 2) {
      return const CidrInfo(
        cidr: '',
        networkAddress: '',
        broadcastAddress: '',
        subnetMask: '',
        wildcardMask: '',
        firstHost: '',
        lastHost: '',
        totalAddresses: 0,
        usableHosts: 0,
        binaryMask: '',
        error: 'Enter IPv4 CIDR like 192.168.1.0/24',
      );
    }
    final List<String> octets = parts[0].split('.');
    final int? prefix = int.tryParse(parts[1].trim());
    if (octets.length != 4 || prefix == null || prefix < 0 || prefix > 32) {
      return const CidrInfo(
        cidr: '',
        networkAddress: '',
        broadcastAddress: '',
        subnetMask: '',
        wildcardMask: '',
        firstHost: '',
        lastHost: '',
        totalAddresses: 0,
        usableHosts: 0,
        binaryMask: '',
        error: 'Invalid IPv4 address or prefix (/0 to /32).',
      );
    }
    int ip = 0;
    for (final String o in octets) {
      final int? n = int.tryParse(o.trim());
      if (n == null || n < 0 || n > 255) {
        return const CidrInfo(
          cidr: '',
          networkAddress: '',
          broadcastAddress: '',
          subnetMask: '',
          wildcardMask: '',
          firstHost: '',
          lastHost: '',
          totalAddresses: 0,
          usableHosts: 0,
          binaryMask: '',
          error: 'Octets must be integers between 0 and 255.',
        );
      }
      ip = (ip << 8) | n;
    }
    final int mask = prefix == 0 ? 0 : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;
    final int wildcard = (~mask) & 0xFFFFFFFF;
    final int network = ip & mask;
    final int broadcast = network | wildcard;
    final int total = 1 << (32 - prefix);
    final int usable = prefix >= 31 ? total : math.max(0, total - 2);
    final int first = prefix >= 31 ? network : network + 1;
    final int last = prefix >= 31 ? broadcast : broadcast - 1;
    String fmtIp(int v) =>
        '${(v >> 24) & 0xFF}.${(v >> 16) & 0xFF}.${(v >> 8) & 0xFF}.${v & 0xFF}';
    final String binMask = <String>[
      for (int shift in <int>[24, 16, 8, 0])
        ((mask >> shift) & 0xFF).toRadixString(2).padLeft(8, '0'),
    ].join('.');
    return CidrInfo(
      cidr: '${fmtIp(network)}/$prefix',
      networkAddress: fmtIp(network),
      broadcastAddress: fmtIp(broadcast),
      subnetMask: fmtIp(mask),
      wildcardMask: fmtIp(wildcard),
      firstHost: fmtIp(first),
      lastHost: fmtIp(last),
      totalAddresses: total,
      usableHosts: usable,
      binaryMask: binMask,
    );
  }

  static String generateUlid([math.Random? rng, DateTime? now]) {
    const String crockford = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
    final int ts = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final StringBuffer sb = StringBuffer();
    int t = ts;
    final List<String> timeChars = List<String>.filled(10, '0');
    for (int i = 9; i >= 0; i--) {
      timeChars[i] = crockford[t % 32];
      t ~/= 32;
    }
    sb.writeAll(timeChars);
    final math.Random r = rng ?? math.Random.secure();
    for (int i = 0; i < 16; i++) {
      sb.write(crockford[r.nextInt(32)]);
    }
    return sb.toString();
  }

  static Map<String, String> convertCases(String raw) {
    final List<String> words = _splitWords(raw);
    if (words.isEmpty) {
      return const <String, String>{};
    }
    final String lower = words.map((String w) => w.toLowerCase()).join(' ');
    String cap(String w) =>
        w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}';
    final String camel =
        words.first.toLowerCase() + words.skip(1).map(cap).join();
    final String pascal = words.map(cap).join();
    final String snake = words.map((String w) => w.toLowerCase()).join('_');
    final String kebab = words.map((String w) => w.toLowerCase()).join('-');
    final String constant = words.map((String w) => w.toUpperCase()).join('_');
    final String title = words.map(cap).join(' ');
    return <String, String>{
      'camelCase': camel,
      'PascalCase': pascal,
      'snake_case': snake,
      'kebab-case / slug': kebab,
      'CONSTANT_CASE': constant,
      'Title Case': title,
      'lowercase': lower,
    };
  }

  static List<String> _splitWords(String raw) {
    final String spaced = raw
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (Match m) => '${m[1]} ${m[2]}',
        )
        .replaceAll(RegExp(r'[_\-./\s]+'), ' ')
        .trim();
    if (spaced.isEmpty) return const <String>[];
    return spaced.split(' ').where((String w) => w.isNotEmpty).toList();
  }

  static String explainCron(String expr) {
    final List<String> fields = expr.trim().split(RegExp(r'\s+'));
    if (fields.length != 5) {
      return 'Standard cron requires 5 space-separated fields: min hour day month weekday.';
    }
    final String min = fields[0];
    final String hour = fields[1];
    final String dom = fields[2];
    final String mon = fields[3];
    final String dow = fields[4];

    String part(String value, String unit) {
      if (value == '*') return 'every $unit';
      if (value.startsWith('*/')) return 'every ${value.substring(2)} ${unit}s';
      return '$unit $value';
    }

    if (expr.trim() == '* * * * *') return 'Every minute';
    if (min == '0' && hour == '0' && dom == '*' && mon == '*' && dow == '*') {
      return 'At midnight every day (00:00)';
    }
    if (min.startsWith('*/') && hour == '*' && dom == '*' && mon == '*' && dow == '*') {
      return 'Every ${min.substring(2)} minutes';
    }
    return 'Runs at ${part(min, 'minute')}, ${part(hour, 'hour')}, '
        '${part(dom, 'day')}, ${part(mon, 'month')}, ${part(dow, 'weekday')}.';
  }

  static TimestampInfo? parseEpochOrIso(String raw, {DateTime? now}) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final DateTime ref = now ?? DateTime.now();
    DateTime? parsed;
    final int? numVal = int.tryParse(trimmed);
    if (numVal != null) {
      if (trimmed.replaceFirst('-', '').length <= 10) {
        parsed = DateTime.fromMillisecondsSinceEpoch(numVal * 1000, isUtc: true);
      } else if (trimmed.replaceFirst('-', '').length <= 13) {
        parsed = DateTime.fromMillisecondsSinceEpoch(numVal, isUtc: true);
      } else {
        parsed = DateTime.fromMicrosecondsSinceEpoch(numVal, isUtc: true);
      }
    } else {
      parsed = DateTime.tryParse(trimmed)?.toUtc();
    }
    if (parsed == null) return null;
    final DateTime local = parsed.toLocal();
    final Duration diff = ref.difference(local);
    final String rel;
    if (diff.inSeconds.abs() < 60) {
      rel = diff.isNegative ? 'in <1 min' : 'just now';
    } else if (diff.inMinutes.abs() < 60) {
      final int m = diff.inMinutes.abs();
      rel = diff.isNegative ? 'in $m min' : '$m min ago';
    } else if (diff.inHours.abs() < 48) {
      final int h = diff.inHours.abs();
      rel = diff.isNegative ? 'in $h hr' : '$h hr ago';
    } else {
      final int d = diff.inDays.abs();
      rel = diff.isNegative ? 'in $d days' : '$d days ago';
    }
    String two(int n) => n.toString().padLeft(2, '0');
    final String localStr =
        '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
    return TimestampInfo(
      seconds: parsed.millisecondsSinceEpoch ~/ 1000,
      milliseconds: parsed.millisecondsSinceEpoch,
      utcIso: parsed.toIso8601String(),
      localDisplay: localStr,
      relative: rel,
    );
  }

  static String generateUuidV4([math.Random? rng]) {
    final math.Random r = rng ?? math.Random.secure();
    final List<int> b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    String hx(int start, int end) =>
        b.sublist(start, end).map((int v) => v.toRadixString(16).padLeft(2, '0')).join();
    return '${hx(0, 4)}-${hx(4, 6)}-${hx(6, 8)}-${hx(8, 10)}-${hx(10, 16)}';
  }

  static String generateToken({int length = 32, math.Random? rng}) {
    const String alphabet =
        'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789_-';
    final math.Random r = rng ?? math.Random.secure();
    return List<String>.generate(
      length,
      (_) => alphabet[r.nextInt(alphabet.length)],
    ).join();
  }

  static String buildBasicAuth(String username, String password) {
    final String creds = '$username:$password';
    return 'Basic ${base64.encode(utf8.encode(creds))}';
  }

  static RegexEvalResult evaluateRegex(
    String pattern,
    String input, {
    bool caseSensitive = true,
    bool multiLine = false,
  }) {
    if (pattern.isEmpty) {
      return const RegexEvalResult(matches: <RegexMatchInfo>[]);
    }
    try {
      final RegExp rx = RegExp(
        pattern,
        caseSensitive: caseSensitive,
        multiLine: multiLine,
      );
      final List<RegexMatchInfo> out = <RegexMatchInfo>[
        for (final RegExpMatch m in rx.allMatches(input))
          RegexMatchInfo(
            text: m.group(0) ?? '',
            start: m.start,
            end: m.end,
            groups: <String?>[
              for (int i = 1; i <= m.groupCount; i++) m.group(i),
            ],
          ),
      ];
      return RegexEvalResult(matches: out);
    } catch (e) {
      return RegexEvalResult(matches: const <RegexMatchInfo>[], error: '$e');
    }
  }

  static const List<HttpStatusEntry> httpStatuses = <HttpStatusEntry>[
    HttpStatusEntry(100, 'Continue', 'Client may send request body'),
    HttpStatusEntry(101, 'Switching Protocols', 'Upgrading HTTP/1.1 connection'),
    HttpStatusEntry(200, 'OK', 'Standard success response'),
    HttpStatusEntry(201, 'Created', 'Resource created; check Location header'),
    HttpStatusEntry(202, 'Accepted', 'Queued for asynchronous processing'),
    HttpStatusEntry(204, 'No Content', 'Success with empty body'),
    HttpStatusEntry(206, 'Partial Content', 'Byte range response served'),
    HttpStatusEntry(301, 'Moved Permanently', 'Resource permanently moved'),
    HttpStatusEntry(302, 'Found', 'Temporary redirect to another URI'),
    HttpStatusEntry(304, 'Not Modified', 'Cached representation still fresh'),
    HttpStatusEntry(307, 'Temporary Redirect', 'Redirect preserving HTTP method'),
    HttpStatusEntry(308, 'Permanent Redirect', 'Permanent preserving HTTP method'),
    HttpStatusEntry(400, 'Bad Request', 'Malformed syntax or validation error'),
    HttpStatusEntry(401, 'Unauthorized', 'Authentication token required or invalid'),
    HttpStatusEntry(403, 'Forbidden', 'Authenticated but lacking permissions'),
    HttpStatusEntry(404, 'Not Found', 'Endpoint or entity does not exist'),
    HttpStatusEntry(405, 'Method Not Allowed', 'HTTP method unsupported by route'),
    HttpStatusEntry(408, 'Request Timeout', 'Server timed out waiting for request'),
    HttpStatusEntry(409, 'Conflict', 'State conflict or duplicate resource'),
    HttpStatusEntry(413, 'Content Too Large', 'Payload exceeds server limit'),
    HttpStatusEntry(415, 'Unsupported Media Type', 'Check Content-Type header'),
    HttpStatusEntry(422, 'Unprocessable Content', 'Semantic validation failure'),
    HttpStatusEntry(429, 'Too Many Requests', 'Rate limit hit; check Retry-After'),
    HttpStatusEntry(500, 'Internal Server Error', 'Unhandled backend exception'),
    HttpStatusEntry(502, 'Bad Gateway', 'Upstream server returned invalid response'),
    HttpStatusEntry(503, 'Service Unavailable', 'Server overloaded or in maintenance'),
    HttpStatusEntry(504, 'Gateway Timeout', 'Upstream timed out waiting to respond'),
  ];

  static const List<MimeTypeEntry> mimeTypes = <MimeTypeEntry>[
    MimeTypeEntry('application/json', '.json', 'Structured API JSON payloads'),
    MimeTypeEntry('application/problem+json', '.json', 'RFC 9457 HTTP error payload'),
    MimeTypeEntry('application/ld+json', '.jsonld', 'Linked Data JSON graph'),
    MimeTypeEntry('application/x-www-form-urlencoded', 'form', 'URL-encoded form key/value pairs'),
    MimeTypeEntry('multipart/form-data', 'form-data', 'File uploads and mixed form fields'),
    MimeTypeEntry('application/xml', '.xml', 'XML request or SOAP envelope'),
    MimeTypeEntry('application/yaml', '.yaml, .yml', 'YAML specifications & OpenAPI'),
    MimeTypeEntry('application/octet-stream', '.bin', 'Arbitrary binary payload'),
    MimeTypeEntry('application/pdf', '.pdf', 'Portable Document Format'),
    MimeTypeEntry('text/plain', '.txt', 'Unformatted UTF-8 text'),
    MimeTypeEntry('text/csv', '.csv', 'Comma-separated table rows'),
    MimeTypeEntry('text/html', '.html, .htm', 'HTML markup document'),
    MimeTypeEntry('text/event-stream', '.sse', 'Server-Sent Events streaming'),
    MimeTypeEntry('image/png', '.png', 'Lossless PNG raster image'),
    MimeTypeEntry('image/jpeg', '.jpg, .jpeg', 'Compressed JPEG image'),
    MimeTypeEntry('image/webp', '.webp', 'Modern web image format'),
    MimeTypeEntry('image/svg+xml', '.svg', 'Scalable vector graphics'),
    MimeTypeEntry('application/gzip', '.gz', 'Gzip compressed stream'),
  ];
}
