import 'dart:convert';
import 'dart:math' as math;

/// Pure-Dart offline utilities powering the Dev Tools toolbox (inspired by it-tools).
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

abstract final class DevToolsLogic {
  static const String sampleJwt =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
      'eyJzdWIiOiJ1c3JfMDE5IiwibmFtZSI6IkdhdXRhbSIsInJvbGUiOiJhZG1pbiIsInNjb3BlcyI6WyJyZWFkOmFwaSIsIndyaXRlOmNvbGxlY3Rpb25zIl0sImlhdCI6MTc1OTI5NjAwMCwiZXhwIjoxODkxMDQwMDAwfQ.'
      'SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c';

  static const String sampleJson =
      '{"service":"postpurush","version":2,"features":["QUERY","Network","JWT"],"meta":{"localFirst":true,"telemetry":false}}';

  /// Decodes a JWT (with optional `'Bearer '` prefix stripped).
  /// When [beautifyJson] is true, formats header & payload with 2-space indent;
  /// otherwise returns compact normalized JSON.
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
      final Map<Object?, Object?> payloadMap = payloadObj is Map<Object?, Object?>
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
      return JsonFormatResult(output: JsonEncoder.withIndent(pad).convert(parsed));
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
}
