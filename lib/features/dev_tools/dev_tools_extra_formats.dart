import 'dart:convert';

/// Result returned by format conversion, validation, and decoding helpers.
class ExtraFormatResult {
  /// Creates a formatting, conversion, or decoding result.
  const ExtraFormatResult({required this.output, this.error});

  /// Creates a successful result with formatted [output].
  const ExtraFormatResult.ok(this.output) : error = null;

  /// Creates a failed result with an [error] message and empty [output].
  const ExtraFormatResult.err(String this.error) : output = '';

  /// Formatted, converted, or decoded text output.
  final String output;

  /// Validation or parsing error message, or `null` when valid.
  final String? error;

  /// Whether the operation succeeded without an error.
  bool get valid => error == null;
}

/// Zero-dependency pure-Dart converters and formatters for YAML, XML, and SQL.
abstract final class ExtraFormats {
  static const JsonEncoder _prettyJson = JsonEncoder.withIndent('  ');

  // ---------------------------------------------------------------------------
  // JSON <-> YAML
  // ---------------------------------------------------------------------------

  /// Validates JSON [source] and formats it as 2-space indented YAML.
  static ExtraFormatResult jsonToYaml(String source) {
    final String trimmed = source.trim();
    if (trimmed.isEmpty) {
      return const ExtraFormatResult.err('Enter JSON to convert to YAML.');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } on FormatException catch (e) {
      return ExtraFormatResult.err('Invalid JSON: ${e.message}');
    } catch (e) {
      return ExtraFormatResult.err('Invalid JSON: $e');
    }

    final StringBuffer buffer = StringBuffer();
    _writeYamlValue(buffer, decoded, indent: 0, isRoot: true);
    return ExtraFormatResult.ok(buffer.toString().trimRight());
  }

  static void _writeYamlValue(
    StringBuffer buffer,
    Object? value, {
    required int indent,
    bool isRoot = false,
  }) {
    if (value == null) {
      buffer.write('null');
      return;
    }
    if (value is bool) {
      buffer.write(value ? 'true' : 'false');
      return;
    }
    if (value is num) {
      buffer.write(value.toString());
      return;
    }
    if (value is String) {
      _writeYamlString(buffer, value, indent: indent);
      return;
    }
    if (value is List<Object?>) {
      if (value.isEmpty) {
        buffer.write('[]');
        return;
      }
      final String pad = '  ' * indent;
      for (int i = 0; i < value.length; i++) {
        if (!isRoot || i > 0) {
          buffer.write('\n');
        }
        buffer.write('$pad- ');
        final Object? item = value[i];
        if (item is Map<String, Object?> && item.isNotEmpty) {
          _writeYamlMapEntries(
            buffer,
            item,
            indent: indent + 1,
            inlineFirstKey: true,
          );
        } else if (item is List<Object?> && item.isNotEmpty) {
          _writeYamlValue(buffer, item, indent: indent + 1);
        } else {
          _writeYamlValue(buffer, item, indent: indent + 1);
        }
      }
      return;
    }
    if (value is Map<String, Object?>) {
      if (value.isEmpty) {
        buffer.write('{}');
        return;
      }
      _writeYamlMapEntries(
        buffer,
        value,
        indent: indent,
        inlineFirstKey: isRoot,
      );
      return;
    }
    buffer.write(_quoteYamlString(value.toString()));
  }

  static void _writeYamlMapEntries(
    StringBuffer buffer,
    Map<String, Object?> map, {
    required int indent,
    required bool inlineFirstKey,
  }) {
    final String pad = '  ' * indent;
    int index = 0;
    for (final MapEntry<String, Object?> entry in map.entries) {
      if (index > 0 || !inlineFirstKey) {
        buffer.write('\n$pad');
      }
      buffer.write(_formatYamlKey(entry.key));
      buffer.write(':');

      final Object? val = entry.value;
      if (val is Map<String, Object?> && val.isNotEmpty) {
        _writeYamlValue(buffer, val, indent: indent + 1);
      } else if (val is List<Object?> && val.isNotEmpty) {
        _writeYamlValue(buffer, val, indent: indent + 1);
      } else if (val is String && _shouldUseBlockScalar(val)) {
        buffer.write(' ');
        _writeYamlBlockString(buffer, val, indent: indent + 1);
      } else {
        buffer.write(' ');
        _writeYamlValue(buffer, val, indent: indent + 1);
      }
      index++;
    }
  }

  static void _writeYamlString(
    StringBuffer buffer,
    String value, {
    required int indent,
  }) {
    if (_shouldUseBlockScalar(value)) {
      _writeYamlBlockString(buffer, value, indent: indent);
      return;
    }
    if (_needsYamlQuoting(value)) {
      buffer.write(_quoteYamlString(value));
      return;
    }
    buffer.write(value);
  }

  static bool _shouldUseBlockScalar(String value) {
    if (!value.contains('\n')) return false;
    // Keep strings with carriage returns or control chars in double quotes so
    // exact byte/char escapes remain lossless.
    for (int i = 0; i < value.length; i++) {
      final int code = value.codeUnitAt(i);
      if (code == 0x0A || code == 0x09) continue;
      if (code < 0x20 || code == 0x7F) return false;
    }
    return true;
  }

  static void _writeYamlBlockString(
    StringBuffer buffer,
    String value, {
    required int indent,
  }) {
    final String chomp;
    String body = value;
    if (!value.endsWith('\n')) {
      chomp = '|-';
    } else if (value.endsWith('\n\n')) {
      chomp = '|+';
      body = value.substring(0, value.length - 1);
    } else {
      chomp = '|';
      body = value.substring(0, value.length - 1);
    }

    buffer.write(chomp);
    final String pad = '  ' * indent;
    final List<String> lines = body.split('\n');
    for (final String line in lines) {
      buffer.write('\n');
      if (line.isNotEmpty) {
        buffer.write(pad);
        buffer.write(line);
      }
    }
  }

  static String _formatYamlKey(String key) {
    if (key.isEmpty || _needsYamlQuoting(key, isKey: true)) {
      return _quoteYamlString(key);
    }
    return key;
  }

  static bool _needsYamlQuoting(String value, {bool isKey = false}) {
    if (value.isEmpty) return true;
    if (value != value.trim()) return true;

    final String lower = value.toLowerCase();
    if (_yamlReservedWords.contains(lower)) return true;
    if (num.tryParse(value) != null) return true;
    if (_looksLikeBaseRadixNumber(lower)) return true;

    const String leadingSpecial = '-?:,*&!|>\'"%@`';
    if (leadingSpecial.contains(value[0])) return true;

    for (int i = 0; i < value.length; i++) {
      final int code = value.codeUnitAt(i);
      if (code < 0x20 || code == 0x7F) return true;
      final String ch = value[i];
      if (ch == '{' || ch == '}' || ch == '[' || ch == ']') return true;
      if (ch == '#') {
        if (i == 0 || value[i - 1] == ' ' || value[i - 1] == '\t') return true;
      }
      if (ch == ':') {
        if (isKey) return true;
        if (i + 1 == value.length || value[i + 1] == ' ') return true;
      }
      if (isKey && (ch == ',' || ch == '"' || ch == '\'')) return true;
    }
    return false;
  }

  static bool _looksLikeBaseRadixNumber(String lower) {
    if (lower.startsWith('0x') ||
        lower.startsWith('0o') ||
        lower.startsWith('0b')) {
      return true;
    }
    if (lower == '.inf' ||
        lower == '+.inf' ||
        lower == '-.inf' ||
        lower == '.nan') {
      return true;
    }
    return false;
  }

  static const Set<String> _yamlReservedWords = <String>{
    'true',
    'false',
    'yes',
    'no',
    'on',
    'off',
    'y',
    'n',
    'null',
    '~',
  };

  static String _quoteYamlString(String value) {
    final StringBuffer sb = StringBuffer('"');
    for (int i = 0; i < value.length; i++) {
      final int code = value.codeUnitAt(i);
      switch (code) {
        case 0x22:
          sb.write(r'\"');
        case 0x5C:
          sb.write(r'\\');
        case 0x08:
          sb.write(r'\b');
        case 0x0C:
          sb.write(r'\f');
        case 0x0A:
          sb.write(r'\n');
        case 0x0D:
          sb.write(r'\r');
        case 0x09:
          sb.write(r'\t');
        default:
          if (code < 0x20 || code == 0x7F) {
            sb.write('\\u${code.toRadixString(16).padLeft(4, '0')}');
          } else {
            sb.writeCharCode(code);
          }
      }
    }
    sb.write('"');
    return sb.toString();
  }

  /// Parses YAML [source] and serializes it to JSON.
  ///
  /// Supports nested indentation maps and lists, `- item`, `- key: val`
  /// list-of-maps, inline `[a, b]` and `{k: v}`, `'...'` and `"..."` scalars,
  /// `#` comments, `null`/`~`, booleans, numbers, and `|`/`>` multi-line blocks.
  static ExtraFormatResult yamlToJson(String source, {bool pretty = true}) {
    if (source.trim().isEmpty) {
      return const ExtraFormatResult.err('Enter YAML to convert to JSON.');
    }
    try {
      final _YamlParser parser = _YamlParser(source);
      final Object? parsed = parser.parse();
      final String output = pretty
          ? _prettyJson.convert(parsed)
          : jsonEncode(parsed);
      return ExtraFormatResult.ok(output);
    } on FormatException catch (e) {
      return ExtraFormatResult.err(e.message);
    } catch (e) {
      return ExtraFormatResult.err('Invalid YAML: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // XML formatting and XML <-> JSON
  // ---------------------------------------------------------------------------

  /// Validates and formats XML [source] as 2-space pretty XML or minified XML.
  static ExtraFormatResult formatXml(String source, {bool minify = false}) {
    if (source.trim().isEmpty) {
      return const ExtraFormatResult.err('Enter XML to format.');
    }
    try {
      final _XmlDocument doc = _XmlParser(source).parse(requireSingleRoot: false);
      final StringBuffer sb = StringBuffer();
      for (int i = 0; i < doc.nodes.length; i++) {
        _writeFormattedXmlNode(
          sb,
          doc.nodes[i],
          indent: 0,
          minify: minify,
          isFirstTopLevel: i == 0,
        );
      }
      return ExtraFormatResult.ok(sb.toString().trimRight());
    } on FormatException catch (e) {
      return ExtraFormatResult.err(e.message);
    } catch (e) {
      return ExtraFormatResult.err('Invalid XML: $e');
    }
  }

  static void _writeFormattedXmlNode(
    StringBuffer sb,
    _XmlNode node, {
    required int indent,
    required bool minify,
    bool isFirstTopLevel = false,
  }) {
    final String pad = minify ? '' : '  ' * indent;
    if (node is _XmlProcessingInstruction) {
      if (!minify && !isFirstTopLevel) sb.write('\n');
      sb.write('$pad<?${node.target}${node.data.isEmpty ? '' : ' ${node.data}'}?>');
      return;
    }
    if (node is _XmlDeclaration) {
      if (!minify && !isFirstTopLevel) sb.write('\n');
      sb.write('$pad<!${node.content}>');
      return;
    }
    if (node is _XmlComment) {
      if (!minify && !isFirstTopLevel) sb.write('\n');
      sb.write('$pad<!--${node.content}-->');
      return;
    }
    if (node is _XmlCdata) {
      sb.write('<![CDATA[${node.content}]]>');
      return;
    }
    if (node is _XmlText) {
      sb.write(_escapeXmlText(node.text));
      return;
    }
    if (node is _XmlElement) {
      if (!minify && !isFirstTopLevel) {
        sb.write('\n$pad');
      }
      sb.write('<${node.name}');
      for (final MapEntry<String, String> attr in node.attributes.entries) {
        sb.write(' ${attr.key}="${_escapeXmlAttr(attr.value)}"');
      }

      final List<_XmlNode> significantChildren = _significantXmlChildren(
        node.children,
        trimInlineText: minify,
      );

      if (significantChildren.isEmpty) {
        if (node.selfClosing) {
          sb.write('/>');
        } else {
          sb.write('></${node.name}>');
        }
        return;
      }

      sb.write('>');

      final bool onlyInlineContent = significantChildren.every(
        (_XmlNode c) => c is _XmlText || c is _XmlCdata,
      );
      final bool hasNewlineText =
          onlyInlineContent &&
          significantChildren.any(
            (_XmlNode c) => c is _XmlText && c.text.contains('\n'),
          );

      if (onlyInlineContent && (!hasNewlineText || minify)) {
        for (final _XmlNode child in significantChildren) {
          if (child is _XmlText) {
            final String text = minify
                ? child.text.trim()
                : child.text;
            sb.write(_escapeXmlText(text));
          } else {
            _writeFormattedXmlNode(sb, child, indent: indent + 1, minify: minify);
          }
        }
        sb.write('</${node.name}>');
        return;
      }

      for (final _XmlNode child in significantChildren) {
        if (child is _XmlText) {
          final String trimmed = child.text.trim();
          if (trimmed.isEmpty) continue;
          if (!minify) sb.write('\n${'  ' * (indent + 1)}');
          sb.write(_escapeXmlText(trimmed));
        } else if (child is _XmlCdata) {
          if (!minify) sb.write('\n${'  ' * (indent + 1)}');
          _writeFormattedXmlNode(sb, child, indent: indent + 1, minify: minify);
        } else {
          _writeFormattedXmlNode(
            sb,
            child,
            indent: indent + 1,
            minify: minify,
          );
        }
      }
      if (!minify) sb.write('\n$pad');
      sb.write('</${node.name}>');
    }
  }

  static List<_XmlNode> _significantXmlChildren(
    List<_XmlNode> children, {
    required bool trimInlineText,
  }) {
    final bool hasElementOrComment = children.any(
      (_XmlNode c) =>
          c is _XmlElement || c is _XmlComment || c is _XmlProcessingInstruction,
    );
    final List<_XmlNode> out = <_XmlNode>[];
    for (final _XmlNode child in children) {
      if (child is _XmlText) {
        if (hasElementOrComment && child.text.trim().isEmpty) {
          continue;
        }
        if (!hasElementOrComment && child.text.trim().isEmpty && trimInlineText) {
          continue;
        }
        out.add(child);
      } else {
        out.add(child);
      }
    }
    return out;
  }

  /// Converts XML [source] to pretty-printed JSON.
  ///
  /// Element attributes are stored under `@attributes`, and text nodes are
  /// flattened when no attributes or child elements are present (or stored under
  /// `#text` alongside `@attributes` or child elements).
  static ExtraFormatResult xmlToJson(String source) {
    if (source.trim().isEmpty) {
      return const ExtraFormatResult.err('Enter XML to convert to JSON.');
    }
    try {
      final _XmlDocument doc = _XmlParser(source).parse(requireSingleRoot: true);
      final _XmlElement? root = doc.rootElement;
      if (root == null) {
        return const ExtraFormatResult.err('XML document has no root element.');
      }
      final Map<String, Object?> jsonRoot = <String, Object?>{
        root.name: _xmlElementToJson(root),
      };
      return ExtraFormatResult.ok(_prettyJson.convert(jsonRoot));
    } on FormatException catch (e) {
      return ExtraFormatResult.err(e.message);
    } catch (e) {
      return ExtraFormatResult.err('Invalid XML: $e');
    }
  }

  static Object? _xmlElementToJson(_XmlElement element) {
    final List<_XmlElement> childElements = <_XmlElement>[];
    final StringBuffer textBuf = StringBuffer();
    bool hasCdata = false;

    for (final _XmlNode child in element.children) {
      if (child is _XmlElement) {
        childElements.add(child);
      } else if (child is _XmlText) {
        textBuf.write(child.text);
      } else if (child is _XmlCdata) {
        hasCdata = true;
        textBuf.write(child.content);
      }
    }

    final String rawText = textBuf.toString();
    final String trimmedText = rawText.trim();
    final bool hasText = trimmedText.isNotEmpty || (hasCdata && rawText.isNotEmpty);
    final String effectiveText = childElements.isEmpty && !hasCdata
        ? (rawText.trim().isEmpty ? '' : rawText)
        : trimmedText;

    if (element.attributes.isEmpty && childElements.isEmpty) {
      return effectiveText;
    }

    final Map<String, Object?> map = <String, Object?>{};
    if (element.attributes.isNotEmpty) {
      map['@attributes'] = Map<String, String>.from(element.attributes);
    }

    for (final _XmlElement child in childElements) {
      final Object? childJson = _xmlElementToJson(child);
      if (map.containsKey(child.name)) {
        final Object? existing = map[child.name];
        if (existing is List<Object?>) {
          existing.add(childJson);
        } else {
          map[child.name] = <Object?>[existing, childJson];
        }
      } else {
        map[child.name] = childJson;
      }
    }

    if (hasText) {
      map['#text'] = childElements.isEmpty ? effectiveText : trimmedText;
    }

    return map;
  }

  /// Converts JSON [source] to formatted XML wrapped in [rootName] when needed.
  ///
  /// Recognizes `@attributes` and `#text` so payloads from [xmlToJson]
  /// round-trip cleanly.
  static ExtraFormatResult jsonToXml(
    String source, {
    String rootName = 'root',
  }) {
    final String trimmed = source.trim();
    if (trimmed.isEmpty) {
      return const ExtraFormatResult.err('Enter JSON to convert to XML.');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } on FormatException catch (e) {
      return ExtraFormatResult.err('Invalid JSON: ${e.message}');
    } catch (e) {
      return ExtraFormatResult.err('Invalid JSON: $e');
    }

    final String safeRoot = _sanitizeXmlName(rootName, fallback: 'root');
    final _XmlElement rootElement;

    if (decoded is Map<String, Object?> && decoded.length == 1) {
      final String onlyKey = decoded.keys.first;
      final bool isMetaKey = onlyKey.startsWith('@') || onlyKey.startsWith('#');
      if (!isMetaKey &&
          _isValidXmlName(onlyKey) &&
          (rootName == 'root' || onlyKey == safeRoot)) {
        rootElement = _jsonEntryToXmlElement(onlyKey, decoded.values.first);
      } else {
        rootElement = _jsonEntryToXmlElement(safeRoot, decoded);
      }
    } else {
      rootElement = _jsonEntryToXmlElement(safeRoot, decoded);
    }

    final StringBuffer sb = StringBuffer('<?xml version="1.0" encoding="UTF-8"?>');
    _writeFormattedXmlNode(sb, rootElement, indent: 0, minify: false);
    return ExtraFormatResult.ok(sb.toString());
  }

  static _XmlElement _jsonEntryToXmlElement(String tagName, Object? value) {
    final String safeName = _sanitizeXmlName(tagName, fallback: 'item');
    if (value == null) {
      return _XmlElement(
        name: safeName,
        attributes: const <String, String>{},
        children: const <_XmlNode>[],
        selfClosing: true,
      );
    }
    if (value is bool || value is num || value is String) {
      final String text = value.toString();
      return _XmlElement(
        name: safeName,
        attributes: const <String, String>{},
        children: text.isEmpty ? const <_XmlNode>[] : <_XmlNode>[_XmlText(text)],
        selfClosing: text.isEmpty,
      );
    }
    if (value is List<Object?>) {
      final List<_XmlNode> children = <_XmlNode>[
        for (final Object? item in value) _jsonEntryToXmlElement('item', item),
      ];
      return _XmlElement(
        name: safeName,
        attributes: const <String, String>{},
        children: children,
        selfClosing: children.isEmpty,
      );
    }
    if (value is Map<String, Object?>) {
      final Map<String, String> attrs = <String, String>{};
      final Object? rawAttrs = value['@attributes'];
      if (rawAttrs is Map<Object?, Object?>) {
        for (final MapEntry<Object?, Object?> entry in rawAttrs.entries) {
          final String attrName = _sanitizeXmlName(
            entry.key?.toString() ?? '',
            fallback: 'attr',
          );
          attrs[attrName] = entry.value?.toString() ?? '';
        }
      }

      final List<_XmlNode> children = <_XmlNode>[];
      for (final MapEntry<String, Object?> entry in value.entries) {
        if (entry.key == '@attributes') continue;
        if (entry.key == '#text') {
          final String text = entry.value?.toString() ?? '';
          if (text.isNotEmpty) {
            children.add(_XmlText(text));
          }
          continue;
        }
        final Object? childVal = entry.value;
        if (childVal is List<Object?>) {
          if (childVal.isEmpty) {
            children.add(
              _XmlElement(
                name: _sanitizeXmlName(entry.key, fallback: 'item'),
                attributes: const <String, String>{},
                children: const <_XmlNode>[],
                selfClosing: true,
              ),
            );
          } else {
            for (final Object? item in childVal) {
              children.add(_jsonEntryToXmlElement(entry.key, item));
            }
          }
        } else {
          children.add(_jsonEntryToXmlElement(entry.key, childVal));
        }
      }

      return _XmlElement(
        name: safeName,
        attributes: attrs,
        children: children,
        selfClosing: children.isEmpty,
      );
    }
    return _XmlElement(
      name: safeName,
      attributes: const <String, String>{},
      children: <_XmlNode>[_XmlText(value.toString())],
      selfClosing: false,
    );
  }

  static String _escapeXmlText(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
  }

  static String _escapeXmlAttr(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static bool _isValidXmlName(String name) {
    if (name.isEmpty) return false;
    final int first = name.codeUnitAt(0);
    if (!_isXmlNameStartChar(first)) return false;
    for (int i = 1; i < name.length; i++) {
      if (!_isXmlNameChar(name.codeUnitAt(i))) return false;
    }
    return true;
  }

  static String _sanitizeXmlName(String raw, {required String fallback}) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) return fallback;
    final StringBuffer sb = StringBuffer();
    for (int i = 0; i < trimmed.length; i++) {
      final int code = trimmed.codeUnitAt(i);
      if (i == 0) {
        if (_isXmlNameStartChar(code)) {
          sb.writeCharCode(code);
        } else if (_isXmlNameChar(code)) {
          sb.write('_');
          sb.writeCharCode(code);
        } else {
          sb.write('_');
        }
      } else {
        sb.write(_isXmlNameChar(code) ? String.fromCharCode(code) : '_');
      }
    }
    final String candidate = sb.toString();
    return candidate.isEmpty ? fallback : candidate;
  }

  static bool _isXmlNameStartChar(int code) {
    return (code >= 0x41 && code <= 0x5A) || // A-Z
        (code >= 0x61 && code <= 0x7A) || // a-z
        code == 0x5F || // _
        code == 0x3A || // :
        code >= 0xC0;
  }

  static bool _isXmlNameChar(int code) {
    return _isXmlNameStartChar(code) ||
        (code >= 0x30 && code <= 0x39) || // 0-9
        code == 0x2D || // -
        code == 0x2E; // .
  }

  // ---------------------------------------------------------------------------
  // SQL formatter
  // ---------------------------------------------------------------------------

  /// Formats SQL [source] with clean clause line breaks, indented column lists,
  /// and preserved strings/comments.
  static ExtraFormatResult formatSql(
    String source, {
    bool uppercaseKeywords = true,
  }) {
    if (source.trim().isEmpty) {
      return const ExtraFormatResult.err('Enter SQL to format.');
    }
    try {
      final List<_SqlToken> tokens = _tokenizeSql(source);
      final String formatted = _formatSqlTokens(
        tokens,
        uppercaseKeywords: uppercaseKeywords,
      );
      return ExtraFormatResult.ok(formatted);
    } on FormatException catch (e) {
      return ExtraFormatResult.err(e.message);
    } catch (e) {
      return ExtraFormatResult.err('Invalid SQL: $e');
    }
  }
}

// =============================================================================
// YAML parser
// =============================================================================

class _YamlLine {
  const _YamlLine({
    required this.lineNumber,
    required this.indent,
    required this.rawContent,
    required this.content,
    required this.isBlank,
  });

  final int lineNumber;
  final int indent;
  final String rawContent;
  final String content;
  final bool isBlank;
}

class _YamlParser {
  _YamlParser(String source) : _lines = _preprocess(source);

  final List<_YamlLine> _lines;
  int _cursor = 0;

  static List<_YamlLine> _preprocess(String source) {
    final String normalized = source
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final List<String> rawLines = normalized.split('\n');
    final List<_YamlLine> result = <_YamlLine>[];
    for (int i = 0; i < rawLines.length; i++) {
      final String raw = rawLines[i];
      int indent = 0;
      while (indent < raw.length) {
        final String ch = raw[indent];
        if (ch == ' ') {
          indent++;
        } else if (ch == '\t') {
          throw FormatException(
            'Tabs are not allowed for YAML indentation (line ${i + 1}).',
          );
        } else {
          break;
        }
      }
      final String afterIndent = raw.substring(indent);
      final String stripped = _stripInlineComment(afterIndent).trimRight();
      result.add(
        _YamlLine(
          lineNumber: i + 1,
          indent: indent,
          rawContent: afterIndent,
          content: stripped,
          isBlank: stripped.isEmpty,
        ),
      );
    }
    return result;
  }

  static String _stripInlineComment(String line) {
    String? quote;
    for (int i = 0; i < line.length; i++) {
      final String ch = line[i];
      if (quote != null) {
        if (quote == '"' && ch == '\\' && i + 1 < line.length) {
          i++;
          continue;
        }
        if (quote == '\'' &&
            ch == '\'' &&
            i + 1 < line.length &&
            line[i + 1] == '\'') {
          i++;
          continue;
        }
        if (ch == quote) {
          quote = null;
        }
        continue;
      }
      if (ch == '\'' || ch == '"') {
        quote = ch;
        continue;
      }
      if (ch == '#') {
        if (i == 0 || line[i - 1] == ' ' || line[i - 1] == '\t') {
          return line.substring(0, i);
        }
      }
    }
    return line;
  }

  void _skipIgnorable() {
    while (_cursor < _lines.length) {
      final _YamlLine line = _lines[_cursor];
      if (line.isBlank) {
        _cursor++;
        continue;
      }
      if (line.indent == 0 && line.content == '---') {
        _cursor++;
        continue;
      }
      break;
    }
  }

  bool _isAtDocumentEnd() {
    if (_cursor >= _lines.length) return true;
    final _YamlLine line = _lines[_cursor];
    return line.indent == 0 && line.content == '...';
  }

  Object? parse() {
    _skipIgnorable();
    if (_isAtDocumentEnd()) {
      return null;
    }

    final _YamlLine first = _lines[_cursor];
    if (_isListLine(first.content) ||
        _findMappingColon(first.content) != -1) {
      final Object? value = _parseBlock(first.indent);
      _skipIgnorable();
      if (!_isAtDocumentEnd()) {
        final _YamlLine trailing = _lines[_cursor];
        throw FormatException(
          'Unexpected YAML indentation or content at line ${trailing.lineNumber}.',
        );
      }
      return value;
    }

    if (_isBlockScalarHeader(first.content)) {
      _cursor++;
      return _parseBlockScalar(first.content, parentIndent: first.indent);
    }

    final Object? scalar = _parseScalar(first.content, first.lineNumber);
    _cursor++;
    _skipIgnorable();
    if (!_isAtDocumentEnd()) {
      final _YamlLine trailing = _lines[_cursor];
      throw FormatException(
        'Unexpected content after root scalar at line ${trailing.lineNumber}.',
      );
    }
    return scalar;
  }

  Object? _parseBlock(int expectedIndent) {
    _skipIgnorable();
    if (_isAtDocumentEnd()) return null;
    final _YamlLine first = _lines[_cursor];
    if (first.indent < expectedIndent) return null;
    if (_isListLine(first.content)) {
      return _parseList(first.indent);
    }
    return _parseMap(first.indent);
  }

  List<Object?> _parseList(int listIndent) {
    final List<Object?> items = <Object?>[];
    while (!_isAtDocumentEnd()) {
      _skipIgnorable();
      if (_isAtDocumentEnd()) break;
      final _YamlLine line = _lines[_cursor];
      if (line.indent < listIndent) break;
      if (line.indent > listIndent) {
        throw FormatException(
          'Unexpected indentation at line ${line.lineNumber}.',
        );
      }
      if (!_isListLine(line.content)) break;

      final String afterDashRaw = line.content.length > 1
          ? line.content.substring(1)
          : '';
      int extraSpaces = 0;
      while (extraSpaces < afterDashRaw.length &&
          afterDashRaw[extraSpaces] == ' ') {
        extraSpaces++;
      }
      final String remainder = afterDashRaw.substring(extraSpaces).trimRight();
      final int itemLineNumber = line.lineNumber;
      final int itemIndent = listIndent + 1 + extraSpaces;
      _cursor++;

      if (remainder.isEmpty) {
        _skipIgnorable();
        if (!_isAtDocumentEnd() && _lines[_cursor].indent > listIndent) {
          items.add(_parseBlock(_lines[_cursor].indent));
        } else {
          items.add(null);
        }
        continue;
      }

      if (_isBlockScalarHeader(remainder)) {
        items.add(_parseBlockScalar(remainder, parentIndent: listIndent));
        continue;
      }

      if (_isListLine(remainder)) {
        items.add(_parseInlineNestedList(remainder, itemIndent, itemLineNumber));
        continue;
      }

      final int colonIdx = _findMappingColon(remainder);
      if (colonIdx != -1) {
        items.add(
          _parseMapStartingInline(
            firstEntryText: remainder,
            colonIndex: colonIdx,
            mapIndent: itemIndent,
            lineNumber: itemLineNumber,
          ),
        );
        continue;
      }

      items.add(_parseScalar(remainder, itemLineNumber));
    }
    return items;
  }

  List<Object?> _parseInlineNestedList(
    String firstItemContent,
    int listIndent,
    int lineNumber,
  ) {
    // Reconstruct the inline `- ...` item and continue parsing any sibling items
    // at `listIndent`.
    final List<Object?> nested = <Object?>[];
    final String afterDash = firstItemContent.length > 1
        ? firstItemContent.substring(1).trimLeft()
        : '';
    if (afterDash.isEmpty) {
      _skipIgnorable();
      if (!_isAtDocumentEnd() && _lines[_cursor].indent > listIndent) {
        nested.add(_parseBlock(_lines[_cursor].indent));
      } else {
        nested.add(null);
      }
    } else if (_isBlockScalarHeader(afterDash)) {
      nested.add(_parseBlockScalar(afterDash, parentIndent: listIndent));
    } else {
      final int colonIdx = _findMappingColon(afterDash);
      if (colonIdx != -1) {
        nested.add(
          _parseMapStartingInline(
            firstEntryText: afterDash,
            colonIndex: colonIdx,
            mapIndent: listIndent + 2,
            lineNumber: lineNumber,
          ),
        );
      } else {
        nested.add(_parseScalar(afterDash, lineNumber));
      }
    }

    _skipIgnorable();
    if (!_isAtDocumentEnd() &&
        _lines[_cursor].indent == listIndent &&
        _isListLine(_lines[_cursor].content)) {
      nested.addAll(_parseList(listIndent));
    }
    return nested;
  }

  Map<String, Object?> _parseMapStartingInline({
    required String firstEntryText,
    required int colonIndex,
    required int mapIndent,
    required int lineNumber,
  }) {
    final Map<String, Object?> map = <String, Object?>{};
    _parseMapEntry(
      map: map,
      entryText: firstEntryText,
      colonIndex: colonIndex,
      keyIndent: mapIndent,
      lineNumber: lineNumber,
    );
    _continueMapEntries(map, mapIndent);
    return map;
  }

  Map<String, Object?> _parseMap(int mapIndent) {
    final Map<String, Object?> map = <String, Object?>{};
    _continueMapEntries(map, mapIndent);
    return map;
  }

  void _continueMapEntries(Map<String, Object?> map, int mapIndent) {
    while (!_isAtDocumentEnd()) {
      _skipIgnorable();
      if (_isAtDocumentEnd()) break;
      final _YamlLine line = _lines[_cursor];
      if (line.indent < mapIndent) break;
      if (line.indent > mapIndent) {
        throw FormatException(
          'Unexpected indentation at line ${line.lineNumber}.',
        );
      }
      if (_isListLine(line.content)) break;

      final int colonIdx = _findMappingColon(line.content);
      if (colonIdx == -1) {
        throw FormatException(
          'Expected "key: value" mapping at line ${line.lineNumber}.',
        );
      }
      _cursor++;
      _parseMapEntry(
        map: map,
        entryText: line.content,
        colonIndex: colonIdx,
        keyIndent: mapIndent,
        lineNumber: line.lineNumber,
      );
    }
  }

  void _parseMapEntry({
    required Map<String, Object?> map,
    required String entryText,
    required int colonIndex,
    required int keyIndent,
    required int lineNumber,
  }) {
    final String rawKey = entryText.substring(0, colonIndex).trim();
    final String key = _parseKey(rawKey, lineNumber);
    final String remainder = entryText.substring(colonIndex + 1).trim();

    if (remainder.isEmpty) {
      _skipIgnorable();
      if (!_isAtDocumentEnd()) {
        final _YamlLine next = _lines[_cursor];
        if (next.indent > keyIndent) {
          map[key] = _parseBlock(next.indent);
          return;
        }
        if (next.indent == keyIndent && _isListLine(next.content)) {
          map[key] = _parseList(keyIndent);
          return;
        }
      }
      map[key] = null;
      return;
    }

    if (_isBlockScalarHeader(remainder)) {
      map[key] = _parseBlockScalar(remainder, parentIndent: keyIndent);
      return;
    }

    map[key] = _parseScalar(remainder, lineNumber);
  }

  String _parseBlockScalar(String header, {required int parentIndent}) {
    final bool folded = header[0] == '>';
    String chomp = 'clip';
    int? explicitIndent;

    for (int i = 1; i < header.length; i++) {
      final String ch = header[i];
      if (ch == '-') {
        chomp = 'strip';
      } else if (ch == '+') {
        chomp = 'keep';
      } else if (ch.codeUnitAt(0) >= 0x31 && ch.codeUnitAt(0) <= 0x39) {
        explicitIndent = int.parse(ch);
      }
    }

    int? contentIndent =
        explicitIndent != null ? parentIndent + explicitIndent : null;

    if (contentIndent == null) {
      int probe = _cursor;
      while (probe < _lines.length && _lines[probe].rawContent.trim().isEmpty) {
        probe++;
      }
      if (probe >= _lines.length || _lines[probe].indent <= parentIndent) {
        _cursor = probe;
        return '';
      }
      contentIndent = _lines[probe].indent;
    }

    final List<String> collected = <String>[];
    while (_cursor < _lines.length) {
      final _YamlLine line = _lines[_cursor];
      if (line.indent == 0 &&
          (line.content == '---' || line.content == '...')) {
        break;
      }
      final String fullRaw =
          '${' ' * line.indent}${line.rawContent}'.trimRight();
      if (fullRaw.isEmpty) {
        collected.add('');
        _cursor++;
        continue;
      }
      if (line.indent < contentIndent) {
        break;
      }
      final int extraIndent = line.indent - contentIndent;
      collected.add('${' ' * extraIndent}${line.rawContent}');
      _cursor++;
    }

    int trailingBlankCount = 0;
    while (collected.isNotEmpty && collected.last.isEmpty) {
      collected.removeLast();
      trailingBlankCount++;
    }

    if (collected.isEmpty) {
      if (chomp == 'keep' && trailingBlankCount > 0) {
        return '\n' * trailingBlankCount;
      }
      return '';
    }

    String text;
    if (!folded) {
      text = collected.join('\n');
    } else {
      final StringBuffer sb = StringBuffer();
      bool prevWasFoldedLine = false;
      int pendingBlanks = 0;
      for (int i = 0; i < collected.length; i++) {
        final String line = collected[i];
        if (line.isEmpty) {
          pendingBlanks++;
          continue;
        }
        final bool isIndented = line.startsWith(' ') || line.startsWith('\t');
        if (sb.isEmpty) {
          if (pendingBlanks > 0) {
            sb.write('\n' * pendingBlanks);
            pendingBlanks = 0;
          }
          sb.write(line);
        } else if (pendingBlanks > 0) {
          sb.write('\n' * pendingBlanks);
          if (isIndented || !prevWasFoldedLine) {
            sb.write('\n');
          }
          pendingBlanks = 0;
          sb.write(line);
        } else if (isIndented || !prevWasFoldedLine) {
          sb.write('\n');
          sb.write(line);
        } else {
          sb.write(' ');
          sb.write(line);
        }
        prevWasFoldedLine = !isIndented;
      }
      text = sb.toString();
    }

    switch (chomp) {
      case 'strip':
        return text;
      case 'keep':
        return '$text\n${'\n' * trailingBlankCount}';
      default:
        return '$text\n';
    }
  }

  static bool _isListLine(String content) {
    return content == '-' || content.startsWith('- ');
  }

  static bool _isBlockScalarHeader(String text) {
    if (text.isEmpty) return false;
    if (text[0] != '|' && text[0] != '>') return false;
    if (text.length == 1) return true;
    int minusCount = 0;
    int plusCount = 0;
    int digitCount = 0;
    for (int i = 1; i < text.length; i++) {
      final String ch = text[i];
      if (ch == '-') {
        minusCount++;
      } else if (ch == '+') {
        plusCount++;
      } else if (ch.codeUnitAt(0) >= 0x31 && ch.codeUnitAt(0) <= 0x39) {
        digitCount++;
      } else {
        return false;
      }
    }
    return (minusCount + plusCount <= 1) && digitCount <= 1;
  }

  static int _findMappingColon(String text) {
    String? quote;
    int bracketDepth = 0;
    int braceDepth = 0;
    for (int i = 0; i < text.length; i++) {
      final String ch = text[i];
      if (quote != null) {
        if (quote == '"' && ch == '\\' && i + 1 < text.length) {
          i++;
          continue;
        }
        if (quote == '\'' &&
            ch == '\'' &&
            i + 1 < text.length &&
            text[i + 1] == '\'') {
          i++;
          continue;
        }
        if (ch == quote) {
          quote = null;
        }
        continue;
      }
      if (ch == '\'' || ch == '"') {
        quote = ch;
        continue;
      }
      if (ch == '[') {
        bracketDepth++;
        continue;
      }
      if (ch == ']') {
        if (bracketDepth > 0) bracketDepth--;
        continue;
      }
      if (ch == '{') {
        braceDepth++;
        continue;
      }
      if (ch == '}') {
        if (braceDepth > 0) braceDepth--;
        continue;
      }
      if (ch == ':' && bracketDepth == 0 && braceDepth == 0) {
        if (i + 1 == text.length ||
            text[i + 1] == ' ' ||
            text[i + 1] == '\t') {
          return i;
        }
      }
    }
    return -1;
  }

  static String _parseKey(String rawKey, int lineNumber) {
    if (rawKey.isEmpty) {
      throw FormatException('Empty mapping key at line $lineNumber.');
    }
    if (rawKey.startsWith('\'') && rawKey.endsWith('\'') && rawKey.length >= 2) {
      return _unescapeSingleQuoted(rawKey, lineNumber);
    }
    if (rawKey.startsWith('"') && rawKey.endsWith('"') && rawKey.length >= 2) {
      return _unescapeDoubleQuoted(rawKey, lineNumber);
    }
    return rawKey;
  }

  static Object? _parseScalar(String raw, int lineNumber) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('[')) {
      return _parseInlineList(trimmed, lineNumber);
    }
    if (trimmed.startsWith('{')) {
      return _parseInlineMap(trimmed, lineNumber);
    }
    if (trimmed.startsWith('\'')) {
      return _unescapeSingleQuoted(trimmed, lineNumber);
    }
    if (trimmed.startsWith('"')) {
      return _unescapeDoubleQuoted(trimmed, lineNumber);
    }

    final String lower = trimmed.toLowerCase();
    if (lower == 'null' || trimmed == '~') return null;
    if (lower == 'true') return true;
    if (lower == 'false') return false;

    final int? asInt = int.tryParse(trimmed);
    if (asInt != null) return asInt;

    final double? asDouble = double.tryParse(trimmed);
    if (asDouble != null && !asDouble.isNaN && !asDouble.isInfinite) {
      return asDouble;
    }

    return trimmed;
  }

  static List<Object?> _parseInlineList(String raw, int lineNumber) {
    if (!raw.endsWith(']')) {
      throw FormatException(
        'Unclosed inline YAML list "[" at line $lineNumber.',
      );
    }
    final String inner = raw.substring(1, raw.length - 1).trim();
    if (inner.isEmpty) return <Object?>[];

    final List<String> parts = _splitInlineTopLevel(inner, ',', lineNumber);
    return <Object?>[
      for (final String part in parts) _parseScalar(part, lineNumber),
    ];
  }

  static Map<String, Object?> _parseInlineMap(String raw, int lineNumber) {
    if (!raw.endsWith('}')) {
      throw FormatException(
        'Unclosed inline YAML map "{" at line $lineNumber.',
      );
    }
    final String inner = raw.substring(1, raw.length - 1).trim();
    if (inner.isEmpty) return <String, Object?>{};

    final List<String> parts = _splitInlineTopLevel(inner, ',', lineNumber);
    final Map<String, Object?> map = <String, Object?>{};
    for (final String part in parts) {
      final int colonIdx = _findMappingColon(part);
      if (colonIdx == -1) {
        throw FormatException(
          'Expected "key: value" inside inline map at line $lineNumber.',
        );
      }
      final String key = _parseKey(
        part.substring(0, colonIdx).trim(),
        lineNumber,
      );
      final String valRaw = part.substring(colonIdx + 1).trim();
      map[key] = valRaw.isEmpty ? null : _parseScalar(valRaw, lineNumber);
    }
    return map;
  }

  static List<String> _splitInlineTopLevel(
    String text,
    String delimiter,
    int lineNumber,
  ) {
    final List<String> parts = <String>[];
    String? quote;
    int bracketDepth = 0;
    int braceDepth = 0;
    int start = 0;

    for (int i = 0; i < text.length; i++) {
      final String ch = text[i];
      if (quote != null) {
        if (quote == '"' && ch == '\\' && i + 1 < text.length) {
          i++;
          continue;
        }
        if (quote == '\'' &&
            ch == '\'' &&
            i + 1 < text.length &&
            text[i + 1] == '\'') {
          i++;
          continue;
        }
        if (ch == quote) {
          quote = null;
        }
        continue;
      }
      if (ch == '\'' || ch == '"') {
        quote = ch;
        continue;
      }
      if (ch == '[') {
        bracketDepth++;
        continue;
      }
      if (ch == ']') {
        bracketDepth--;
        if (bracketDepth < 0) {
          throw FormatException(
            'Unexpected "]" in inline collection at line $lineNumber.',
          );
        }
        continue;
      }
      if (ch == '{') {
        braceDepth++;
        continue;
      }
      if (ch == '}') {
        braceDepth--;
        if (braceDepth < 0) {
          throw FormatException(
            'Unexpected "}" in inline collection at line $lineNumber.',
          );
        }
        continue;
      }
      if (ch == delimiter && bracketDepth == 0 && braceDepth == 0) {
        parts.add(text.substring(start, i).trim());
        start = i + 1;
      }
    }

    if (quote != null || bracketDepth != 0 || braceDepth != 0) {
      throw FormatException(
        'Unbalanced quotes or brackets in inline collection at line $lineNumber.',
      );
    }
    final String tail = text.substring(start).trim();
    if (tail.isNotEmpty) {
      parts.add(tail);
    }
    return parts;
  }

  static String _unescapeSingleQuoted(String raw, int lineNumber) {
    if (raw.length < 2 || !raw.endsWith('\'')) {
      throw FormatException(
        'Unterminated single-quoted string at line $lineNumber.',
      );
    }
    final String inner = raw.substring(1, raw.length - 1);
    final StringBuffer sb = StringBuffer();
    for (int i = 0; i < inner.length; i++) {
      if (inner[i] == '\'') {
        if (i + 1 < inner.length && inner[i + 1] == '\'') {
          sb.write('\'');
          i++;
        } else {
          throw FormatException(
            'Unexpected single quote inside string at line $lineNumber.',
          );
        }
      } else {
        sb.write(inner[i]);
      }
    }
    return sb.toString();
  }

  static String _unescapeDoubleQuoted(String raw, int lineNumber) {
    if (raw.length < 2 || !raw.endsWith('"')) {
      throw FormatException(
        'Unterminated double-quoted string at line $lineNumber.',
      );
    }
    final String inner = raw.substring(1, raw.length - 1);
    final StringBuffer sb = StringBuffer();
    for (int i = 0; i < inner.length; i++) {
      final String ch = inner[i];
      if (ch == '"') {
        throw FormatException(
          'Unexpected unescaped quote in string at line $lineNumber.',
        );
      }
      if (ch != '\\') {
        sb.write(ch);
        continue;
      }
      if (i + 1 >= inner.length) {
        throw FormatException(
          'Trailing backslash in string at line $lineNumber.',
        );
      }
      final String esc = inner[++i];
      switch (esc) {
        case '"':
          sb.write('"');
        case '\\':
          sb.write('\\');
        case '/':
          sb.write('/');
        case 'b':
          sb.write('\b');
        case 'f':
          sb.write('\f');
        case 'n':
          sb.write('\n');
        case 'r':
          sb.write('\r');
        case 't':
          sb.write('\t');
        case '0':
          sb.writeCharCode(0);
        case 'u':
          if (i + 4 >= inner.length) {
            throw FormatException(
              'Invalid \\uXXXX escape at line $lineNumber.',
            );
          }
          final String hex = inner.substring(i + 1, i + 5);
          final int? code = int.tryParse(hex, radix: 16);
          if (code == null) {
            throw FormatException(
              'Invalid \\u$hex escape at line $lineNumber.',
            );
          }
          sb.writeCharCode(code);
          i += 4;
        default:
          sb.write(esc);
      }
    }
    return sb.toString();
  }
}

// =============================================================================
// XML parser
// =============================================================================

sealed class _XmlNode {
  const _XmlNode();
}

class _XmlProcessingInstruction extends _XmlNode {
  const _XmlProcessingInstruction(this.target, this.data);

  final String target;
  final String data;
}

class _XmlDeclaration extends _XmlNode {
  const _XmlDeclaration(this.content);

  final String content;
}

class _XmlComment extends _XmlNode {
  const _XmlComment(this.content);

  final String content;
}

class _XmlCdata extends _XmlNode {
  const _XmlCdata(this.content);

  final String content;
}

class _XmlText extends _XmlNode {
  const _XmlText(this.text);

  final String text;
}

class _XmlElement extends _XmlNode {
  const _XmlElement({
    required this.name,
    required this.attributes,
    required this.children,
    required this.selfClosing,
  });

  final String name;
  final Map<String, String> attributes;
  final List<_XmlNode> children;
  final bool selfClosing;
}

class _XmlDocument {
  const _XmlDocument({required this.nodes, required this.rootElement});

  final List<_XmlNode> nodes;
  final _XmlElement? rootElement;
}

class _XmlParser {
  _XmlParser(this._source);

  final String _source;
  int _pos = 0;

  _XmlDocument parse({required bool requireSingleRoot}) {
    final List<_XmlNode> topLevel = <_XmlNode>[];
    final List<_XmlElementBuilder> stack = <_XmlElementBuilder>[];
    _XmlElement? rootElement;
    int rootCount = 0;

    while (_pos < _source.length) {
      if (_source.startsWith('<', _pos)) {
        if (_source.startsWith('<?', _pos)) {
          final _XmlProcessingInstruction pi = _parseProcessingInstruction();
          _appendNode(topLevel, stack, pi);
          continue;
        }
        if (_source.startsWith('<!--', _pos)) {
          final _XmlComment comment = _parseComment();
          _appendNode(topLevel, stack, comment);
          continue;
        }
        if (_source.startsWith('<![CDATA[', _pos)) {
          if (stack.isEmpty) {
            throw const FormatException(
              'CDATA section is not allowed outside an XML element.',
            );
          }
          final _XmlCdata cdata = _parseCdata();
          stack.last.children.add(cdata);
          continue;
        }
        if (_source.startsWith('<!', _pos)) {
          final _XmlDeclaration decl = _parseDeclaration();
          _appendNode(topLevel, stack, decl);
          continue;
        }
        if (_source.startsWith('</', _pos)) {
          final String closeName = _parseClosingTag();
          if (stack.isEmpty) {
            throw FormatException(
              'Unexpected closing tag </$closeName> with no matching opening tag.',
            );
          }
          final _XmlElementBuilder open = stack.removeLast();
          if (open.name != closeName) {
            throw FormatException(
              'Mismatched closing tag </$closeName>; expected </${open.name}>.',
            );
          }
          final _XmlElement built = open.build(selfClosing: false);
          if (stack.isEmpty) {
            topLevel.add(built);
            rootElement ??= built;
          } else {
            stack.last.children.add(built);
          }
          continue;
        }

        final _XmlElementStart start = _parseOpeningTag();
        if (stack.isEmpty) {
          rootCount++;
          if (requireSingleRoot && rootCount > 1) {
            throw const FormatException(
              'XML document must contain a single root element.',
            );
          }
        }
        if (start.selfClosing) {
          final _XmlElement built = _XmlElement(
            name: start.name,
            attributes: start.attributes,
            children: const <_XmlNode>[],
            selfClosing: true,
          );
          if (stack.isEmpty) {
            topLevel.add(built);
            rootElement ??= built;
          } else {
            stack.last.children.add(built);
          }
        } else {
          stack.add(_XmlElementBuilder(start.name, start.attributes));
        }
      } else {
        final int nextLt = _source.indexOf('<', _pos);
        final String rawText = nextLt == -1
            ? _source.substring(_pos)
            : _source.substring(_pos, nextLt);
        _pos = nextLt == -1 ? _source.length : nextLt;
        final String decoded = _decodeXmlEntities(rawText);
        if (stack.isEmpty) {
          if (decoded.trim().isNotEmpty) {
            throw const FormatException(
              'Unexpected text outside root XML element.',
            );
          }
        } else {
          stack.last.children.add(_XmlText(decoded));
        }
      }
    }

    if (stack.isNotEmpty) {
      throw FormatException(
        'Unclosed XML tag <${stack.last.name}>.',
      );
    }
    if (requireSingleRoot && rootElement == null) {
      throw const FormatException('XML document has no root element.');
    }

    return _XmlDocument(nodes: topLevel, rootElement: rootElement);
  }

  static void _appendNode(
    List<_XmlNode> topLevel,
    List<_XmlElementBuilder> stack,
    _XmlNode node,
  ) {
    if (stack.isEmpty) {
      topLevel.add(node);
    } else {
      stack.last.children.add(node);
    }
  }

  _XmlProcessingInstruction _parseProcessingInstruction() {
    final int end = _source.indexOf('?>', _pos + 2);
    if (end == -1) {
      throw const FormatException('Unclosed XML processing instruction "<?".');
    }
    final String inner = _source.substring(_pos + 2, end).trim();
    _pos = end + 2;
    if (inner.isEmpty) {
      throw const FormatException('Empty XML processing instruction.');
    }
    final int split = inner.indexOf(RegExp(r'\s'));
    if (split == -1) {
      return _XmlProcessingInstruction(inner, '');
    }
    return _XmlProcessingInstruction(
      inner.substring(0, split),
      inner.substring(split).trim(),
    );
  }

  _XmlComment _parseComment() {
    final int end = _source.indexOf('-->', _pos + 4);
    if (end == -1) {
      throw const FormatException('Unclosed XML comment "<!--".');
    }
    final String content = _source.substring(_pos + 4, end);
    _pos = end + 3;
    return _XmlComment(content);
  }

  _XmlCdata _parseCdata() {
    final int end = _source.indexOf(']]>', _pos + 9);
    if (end == -1) {
      throw const FormatException('Unclosed XML CDATA section.');
    }
    final String content = _source.substring(_pos + 9, end);
    _pos = end + 3;
    return _XmlCdata(content);
  }

  _XmlDeclaration _parseDeclaration() {
    int i = _pos + 2;
    int bracketDepth = 0;
    String? quote;
    while (i < _source.length) {
      final String ch = _source[i];
      if (quote != null) {
        if (ch == quote) quote = null;
      } else if (ch == '"' || ch == '\'') {
        quote = ch;
      } else if (ch == '[') {
        bracketDepth++;
      } else if (ch == ']' && bracketDepth > 0) {
        bracketDepth--;
      } else if (ch == '>' && bracketDepth == 0) {
        final String content = _source.substring(_pos + 2, i).trim();
        _pos = i + 1;
        return _XmlDeclaration(content);
      }
      i++;
    }
    throw const FormatException('Unclosed XML declaration "<!".');
  }

  String _parseClosingTag() {
    final int end = _source.indexOf('>', _pos + 2);
    if (end == -1) {
      throw const FormatException('Unclosed XML closing tag "</".');
    }
    final String name = _source.substring(_pos + 2, end).trim();
    _pos = end + 1;
    if (!ExtraFormats._isValidXmlName(name)) {
      throw FormatException('Invalid XML closing tag name "$name".');
    }
    return name;
  }

  _XmlElementStart _parseOpeningTag() {
    _pos++; // skip '<'
    _skipWs();
    final String name = _readName();
    if (!ExtraFormats._isValidXmlName(name)) {
      throw FormatException('Invalid XML tag name "$name".');
    }

    final Map<String, String> attributes = <String, String>{};
    while (_pos < _source.length) {
      _skipWs();
      if (_source.startsWith('/>', _pos)) {
        _pos += 2;
        return _XmlElementStart(
          name: name,
          attributes: attributes,
          selfClosing: true,
        );
      }
      if (_source.startsWith('>', _pos)) {
        _pos++;
        return _XmlElementStart(
          name: name,
          attributes: attributes,
          selfClosing: false,
        );
      }

      final String attrName = _readName();
      if (attrName.isEmpty || !ExtraFormats._isValidXmlName(attrName)) {
        throw FormatException(
          'Invalid attribute name near "$attrName" in <$name>.',
        );
      }
      _skipWs();
      if (_pos >= _source.length || _source[_pos] != '=') {
        throw FormatException(
          'Expected "=" after attribute "$attrName" in <$name>.',
        );
      }
      _pos++;
      _skipWs();
      if (_pos >= _source.length ||
          (_source[_pos] != '"' && _source[_pos] != '\'')) {
        throw FormatException(
          'Attribute "$attrName" in <$name> must have a quoted value.',
        );
      }
      final String quote = _source[_pos++];
      final int closeQuote = _source.indexOf(quote, _pos);
      if (closeQuote == -1) {
        throw FormatException(
          'Unterminated attribute value for "$attrName" in <$name>.',
        );
      }
      final String rawAttrVal = _source.substring(_pos, closeQuote);
      attributes[attrName] = _decodeXmlEntities(rawAttrVal);
      _pos = closeQuote + 1;
    }

    throw FormatException('Unclosed XML opening tag <$name>.');
  }

  void _skipWs() {
    while (_pos < _source.length && _isWhitespace(_source.codeUnitAt(_pos))) {
      _pos++;
    }
  }

  String _readName() {
    final int start = _pos;
    while (_pos < _source.length) {
      final int code = _source.codeUnitAt(_pos);
      if (_isWhitespace(code) ||
          code == 0x3D /* = */ ||
          code == 0x3E /* > */ ||
          code == 0x2F /* / */ ||
          code == 0x3C /* < */) {
        break;
      }
      _pos++;
    }
    return _source.substring(start, _pos);
  }

  static bool _isWhitespace(int code) {
    return code == 0x20 || code == 0x09 || code == 0x0A || code == 0x0D;
  }

  static String _decodeXmlEntities(String input) {
    if (!input.contains('&')) return input;
    return input.replaceAllMapped(
      RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|amp|lt|gt|quot|apos);'),
      (Match m) {
        final String token = m.group(1)!;
        switch (token) {
          case 'amp':
            return '&';
          case 'lt':
            return '<';
          case 'gt':
            return '>';
          case 'quot':
            return '"';
          case 'apos':
            return '\'';
          default:
            if (token.startsWith('#x')) {
              final int? cp = int.tryParse(token.substring(2), radix: 16);
              if (cp != null && cp >= 0 && cp <= 0x10FFFF) {
                return String.fromCharCode(cp);
              }
            } else if (token.startsWith('#')) {
              final int? cp = int.tryParse(token.substring(1));
              if (cp != null && cp >= 0 && cp <= 0x10FFFF) {
                return String.fromCharCode(cp);
              }
            }
            return m.group(0)!;
        }
      },
    );
  }
}

class _XmlElementStart {
  const _XmlElementStart({
    required this.name,
    required this.attributes,
    required this.selfClosing,
  });

  final String name;
  final Map<String, String> attributes;
  final bool selfClosing;
}

class _XmlElementBuilder {
  _XmlElementBuilder(this.name, this.attributes);

  final String name;
  final Map<String, String> attributes;
  final List<_XmlNode> children = <_XmlNode>[];

  _XmlElement build({required bool selfClosing}) {
    return _XmlElement(
      name: name,
      attributes: attributes,
      children: children,
      selfClosing: selfClosing,
    );
  }
}

// =============================================================================
// SQL tokenizer & formatter
// =============================================================================

enum _SqlTokenType {
  word,
  number,
  singleQuoted,
  doubleQuoted,
  backtickQuoted,
  lineComment,
  blockComment,
  operatorToken,
  comma,
  semicolon,
  dot,
  openParen,
  closeParen,
}

class _SqlToken {
  const _SqlToken(this.type, this.text);

  final _SqlTokenType type;
  final String text;

  String get upper => text.toUpperCase();
}

const Set<String> _sqlKeywords = <String>{
  'SELECT',
  'DISTINCT',
  'FROM',
  'WHERE',
  'AND',
  'OR',
  'NOT',
  'IN',
  'ON',
  'AS',
  'JOIN',
  'INNER',
  'LEFT',
  'RIGHT',
  'FULL',
  'OUTER',
  'CROSS',
  'GROUP',
  'BY',
  'HAVING',
  'ORDER',
  'ASC',
  'DESC',
  'LIMIT',
  'OFFSET',
  'INSERT',
  'INTO',
  'VALUES',
  'UPDATE',
  'SET',
  'DELETE',
  'CREATE',
  'TABLE',
  'ALTER',
  'DROP',
  'ADD',
  'COLUMN',
  'INDEX',
  'VIEW',
  'UNION',
  'ALL',
  'CASE',
  'WHEN',
  'THEN',
  'ELSE',
  'END',
  'EXISTS',
  'BETWEEN',
  'LIKE',
  'ILIKE',
  'IS',
  'NULL',
  'TRUE',
  'FALSE',
  'DEFAULT',
  'PRIMARY',
  'KEY',
  'FOREIGN',
  'REFERENCES',
  'CONSTRAINT',
  'UNIQUE',
  'CHECK',
  'COUNT',
  'SUM',
  'AVG',
  'MIN',
  'MAX',
  'COALESCE',
  'CAST',
  'USING',
  'WITH',
  'RECURSIVE',
  'RETURNING',
  'TOP',
  'IF',
};

const Set<String> _sqlMajorClauses = <String>{
  'SELECT',
  'FROM',
  'WHERE',
  'GROUP BY',
  'HAVING',
  'ORDER BY',
  'LIMIT',
  'OFFSET',
  'INSERT INTO',
  'VALUES',
  'UPDATE',
  'SET',
  'DELETE FROM',
  'UNION',
  'UNION ALL',
  'RETURNING',
  'WITH',
  'INNER JOIN',
  'LEFT JOIN',
  'RIGHT JOIN',
  'FULL JOIN',
  'FULL OUTER JOIN',
  'LEFT OUTER JOIN',
  'RIGHT OUTER JOIN',
  'CROSS JOIN',
  'JOIN',
};

const Set<String> _sqlListClauses = <String>{
  'SELECT',
  'GROUP BY',
  'ORDER BY',
  'SET',
};

const Set<String> _sqlCompoundClauses = <String>{
  'GROUP BY',
  'ORDER BY',
  'INSERT INTO',
  'DELETE FROM',
  'UNION ALL',
  'INNER JOIN',
  'LEFT JOIN',
  'RIGHT JOIN',
  'FULL JOIN',
  'FULL OUTER JOIN',
  'LEFT OUTER JOIN',
  'RIGHT OUTER JOIN',
  'CROSS JOIN',
  'IS NULL',
  'IS NOT NULL',
  'NOT NULL',
};

List<_SqlToken> _tokenizeSql(String source) {
  final List<_SqlToken> tokens = <_SqlToken>[];
  int i = 0;

  while (i < source.length) {
    final String ch = source[i];
    if (ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r') {
      i++;
      continue;
    }

    if (source.startsWith('--', i)) {
      final int end = source.indexOf('\n', i + 2);
      final String comment = end == -1
          ? source.substring(i).trimRight()
          : source.substring(i, end).trimRight();
      tokens.add(_SqlToken(_SqlTokenType.lineComment, comment));
      i = end == -1 ? source.length : end + 1;
      continue;
    }

    if (source.startsWith('/*', i)) {
      final int end = source.indexOf('*/', i + 2);
      if (end == -1) {
        throw const FormatException('Unclosed SQL block comment "/*".');
      }
      tokens.add(_SqlToken(_SqlTokenType.blockComment, source.substring(i, end + 2)));
      i = end + 2;
      continue;
    }

    if (ch == '\'') {
      final String literal = _readSqlQuoted(source, i, '\'');
      tokens.add(_SqlToken(_SqlTokenType.singleQuoted, literal));
      i += literal.length;
      continue;
    }

    if (ch == '"') {
      final String literal = _readSqlQuoted(source, i, '"');
      tokens.add(_SqlToken(_SqlTokenType.doubleQuoted, literal));
      i += literal.length;
      continue;
    }

    if (ch == '`') {
      final String literal = _readSqlQuoted(source, i, '`');
      tokens.add(_SqlToken(_SqlTokenType.backtickQuoted, literal));
      i += literal.length;
      continue;
    }

    if (ch == ',') {
      tokens.add(const _SqlToken(_SqlTokenType.comma, ','));
      i++;
      continue;
    }
    if (ch == ';') {
      tokens.add(const _SqlToken(_SqlTokenType.semicolon, ';'));
      i++;
      continue;
    }
    if (ch == '.') {
      tokens.add(const _SqlToken(_SqlTokenType.dot, '.'));
      i++;
      continue;
    }
    if (ch == '(') {
      tokens.add(const _SqlToken(_SqlTokenType.openParen, '('));
      i++;
      continue;
    }
    if (ch == ')') {
      tokens.add(const _SqlToken(_SqlTokenType.closeParen, ')'));
      i++;
      continue;
    }

    if (_isSqlDigit(ch.codeUnitAt(0))) {
      int end = i + 1;
      bool seenDot = false;
      while (end < source.length) {
        final int code = source.codeUnitAt(end);
        if (_isSqlDigit(code)) {
          end++;
        } else if (code == 0x2E /* . */ &&
            !seenDot &&
            end + 1 < source.length &&
            _isSqlDigit(source.codeUnitAt(end + 1))) {
          seenDot = true;
          end++;
        } else if ((code == 0x65 || code == 0x45) /* e/E */ &&
            end + 1 < source.length) {
          end++;
          if (source[end] == '+' || source[end] == '-') end++;
        } else if (_isSqlWordChar(code)) {
          end++;
        } else {
          break;
        }
      }
      tokens.add(_SqlToken(_SqlTokenType.number, source.substring(i, end)));
      i = end;
      continue;
    }

    if (_isSqlWordStart(ch.codeUnitAt(0))) {
      int end = i + 1;
      while (end < source.length && _isSqlWordChar(source.codeUnitAt(end))) {
        end++;
      }
      tokens.add(_SqlToken(_SqlTokenType.word, source.substring(i, end)));
      i = end;
      continue;
    }

    // Multi-character operators.
    const List<String> multiOps = <String>[
      '->>',
      '->',
      '::',
      '<=',
      '>=',
      '<>',
      '!=',
      '||',
    ];
    String? matchedOp;
    for (final String op in multiOps) {
      if (source.startsWith(op, i)) {
        matchedOp = op;
        break;
      }
    }
    if (matchedOp != null) {
      tokens.add(_SqlToken(_SqlTokenType.operatorToken, matchedOp));
      i += matchedOp.length;
      continue;
    }

    tokens.add(_SqlToken(_SqlTokenType.operatorToken, ch));
    i++;
  }

  return tokens;
}

String _readSqlQuoted(String source, int start, String quote) {
  int i = start + 1;
  while (i < source.length) {
    final String ch = source[i];
    if (ch == '\\' && i + 1 < source.length && quote != '`') {
      i += 2;
      continue;
    }
    if (ch == quote) {
      if (i + 1 < source.length && source[i + 1] == quote) {
        i += 2;
        continue;
      }
      return source.substring(start, i + 1);
    }
    i++;
  }
  throw FormatException('Unterminated SQL $quote...$quote literal.');
}

bool _isSqlDigit(int code) => code >= 0x30 && code <= 0x39;

bool _isSqlWordStart(int code) {
  return (code >= 0x41 && code <= 0x5A) ||
      (code >= 0x61 && code <= 0x7A) ||
      code == 0x5F ||
      code == 0x24;
}

bool _isSqlWordChar(int code) => _isSqlWordStart(code) || _isSqlDigit(code);

class _SqlParenFrame {
  _SqlParenFrame({required this.isSubquery, required this.baseIndent});

  final bool isSubquery;
  final int baseIndent;
  String activeClause = '';
  bool inBetween = false;
}

String _formatSqlTokens(
  List<_SqlToken> rawTokens, {
  required bool uppercaseKeywords,
}) {
  // Collapse known 2-word and 3-word compound keywords (e.g. INNER JOIN,
  // FULL OUTER JOIN, GROUP BY, IS NOT NULL) into single logical word tokens so
  // clause matching and formatting stay uniform.
  final List<_SqlToken> tokens = _mergeCompoundSqlKeywords(rawTokens);

  final StringBuffer sb = StringBuffer();
  final List<_SqlParenFrame> frames = <_SqlParenFrame>[
    _SqlParenFrame(isSubquery: false, baseIndent: 0),
  ];

  bool lineHasContent = false;
  bool needSpace = false;
  _SqlToken? prevToken;

  void writeNewLine(int indent) {
    final String current = sb.toString();
    if (current.isNotEmpty && !current.endsWith('\n')) {
      sb.write('\n');
    }
    if (indent > 0) {
      sb.write('  ' * indent);
    }
    lineHasContent = false;
    needSpace = false;
  }

  String renderWord(_SqlToken token) {
    if (!uppercaseKeywords) return token.text;
    final List<String> parts = token.upper.split(' ');
    if (parts.every(_sqlKeywords.contains)) {
      return token.upper;
    }
    return token.text;
  }

  for (int i = 0; i < tokens.length; i++) {
    final _SqlToken token = tokens[i];
    final _SqlParenFrame frame = frames.last;
    final int subqueryDepth = frames
        .where((_SqlParenFrame f) => f.isSubquery)
        .length;
    final int clauseIndent = subqueryDepth;
    final int bodyIndent = clauseIndent + 1;

    if (token.type == _SqlTokenType.lineComment) {
      if (lineHasContent) {
        sb.write(' ');
      }
      sb.write(token.text);
      writeNewLine(
        _sqlListClauses.contains(frame.activeClause) ? bodyIndent : clauseIndent,
      );
      prevToken = token;
      continue;
    }

    if (token.type == _SqlTokenType.blockComment) {
      if (lineHasContent && needSpace) {
        sb.write(' ');
      }
      sb.write(token.text);
      lineHasContent = true;
      needSpace = true;
      prevToken = token;
      continue;
    }

    if (token.type == _SqlTokenType.semicolon) {
      sb.write(';');
      lineHasContent = true;
      needSpace = false;
      frame.activeClause = '';
      frame.inBetween = false;
      if (i + 1 < tokens.length) {
        sb.write('\n\n');
        lineHasContent = false;
      }
      prevToken = token;
      continue;
    }

    if (token.type == _SqlTokenType.dot) {
      sb.write('.');
      lineHasContent = true;
      needSpace = false;
      prevToken = token;
      continue;
    }

    if (token.type == _SqlTokenType.operatorToken && token.text == '::') {
      sb.write('::');
      lineHasContent = true;
      needSpace = false;
      prevToken = token;
      continue;
    }

    if (token.type == _SqlTokenType.comma) {
      sb.write(',');
      lineHasContent = true;
      if ((frames.length == 1 || frame.isSubquery) &&
          _sqlListClauses.contains(frame.activeClause)) {
        writeNewLine(bodyIndent);
      } else {
        needSpace = true;
      }
      prevToken = token;
      continue;
    }

    if (token.type == _SqlTokenType.openParen) {
      final bool isSubquery = i + 1 < tokens.length &&
          tokens[i + 1].type == _SqlTokenType.word &&
          (tokens[i + 1].upper == 'SELECT' || tokens[i + 1].upper == 'WITH');
      final bool afterKeyword = prevToken != null &&
          prevToken.type == _SqlTokenType.word &&
          _sqlKeywords.contains(prevToken.upper.split(' ').last) &&
          !_isSqlFunctionName(prevToken.upper);
      final bool inInsertColumns = frame.activeClause == 'INSERT INTO';

      if (lineHasContent &&
          needSpace &&
          (afterKeyword || isSubquery || inInsertColumns)) {
        sb.write(' ');
      }
      sb.write('(');
      lineHasContent = true;
      needSpace = false;

      if (isSubquery) {
        final int innerDepth = subqueryDepth + 1;
        frames.add(_SqlParenFrame(isSubquery: true, baseIndent: innerDepth));
        writeNewLine(innerDepth);
      } else {
        frames.add(_SqlParenFrame(isSubquery: false, baseIndent: clauseIndent));
      }
      prevToken = token;
      continue;
    }

    if (token.type == _SqlTokenType.closeParen) {
      final _SqlParenFrame popped = frames.length > 1
          ? frames.removeLast()
          : frame;
      if (popped.isSubquery) {
        final int newSubDepth = frames
            .where((_SqlParenFrame f) => f.isSubquery)
            .length;
        writeNewLine(newSubDepth);
      }
      sb.write(')');
      lineHasContent = true;
      needSpace = true;
      prevToken = token;
      continue;
    }

    if (token.type == _SqlTokenType.word) {
      final String upper = token.upper;
      final bool isTopLevelOfFrame =
          frames.length == 1 || frame.isSubquery;

      if (isTopLevelOfFrame && _sqlMajorClauses.contains(upper)) {
        if (lineHasContent) {
          writeNewLine(clauseIndent);
        }
        sb.write(renderWord(token));
        frame.activeClause = upper;
        frame.inBetween = false;
        lineHasContent = true;

        if (_sqlListClauses.contains(upper)) {
          writeNewLine(bodyIndent);
        } else {
          needSpace = true;
        }
        prevToken = token;
        continue;
      }

      if (isTopLevelOfFrame && (upper == 'ON' || upper == 'USING') &&
          frame.activeClause.contains('JOIN')) {
        writeNewLine(bodyIndent);
        sb.write(renderWord(token));
        frame.activeClause = upper;
        lineHasContent = true;
        needSpace = true;
        prevToken = token;
        continue;
      }

      if (upper == 'BETWEEN') {
        frame.inBetween = true;
      }

      if (isTopLevelOfFrame && (upper == 'AND' || upper == 'OR')) {
        if (upper == 'AND' && frame.inBetween) {
          frame.inBetween = false;
        } else if (frame.activeClause == 'WHERE' ||
            frame.activeClause == 'HAVING' ||
            frame.activeClause == 'ON') {
          writeNewLine(bodyIndent);
          sb.write(renderWord(token));
          lineHasContent = true;
          needSpace = true;
          prevToken = token;
          continue;
        }
      }

      if (lineHasContent && needSpace) {
        sb.write(' ');
      }
      sb.write(renderWord(token));
      lineHasContent = true;
      needSpace = true;
      prevToken = token;
      continue;
    }

    if (token.type == _SqlTokenType.operatorToken) {
      final bool isUnarySign = (token.text == '-' || token.text == '+') &&
          _isUnarySqlContext(prevToken);
      if (isUnarySign) {
        if (lineHasContent && needSpace) {
          sb.write(' ');
        }
        sb.write(token.text);
        lineHasContent = true;
        needSpace = false;
        prevToken = token;
        continue;
      }

      if (token.text == '*' &&
          prevToken != null &&
          prevToken.type == _SqlTokenType.openParen) {
        sb.write('*');
        lineHasContent = true;
        needSpace = false;
        prevToken = token;
        continue;
      }

      if (lineHasContent && needSpace) {
        sb.write(' ');
      }
      sb.write(token.text);
      lineHasContent = true;
      needSpace = true;
      prevToken = token;
      continue;
    }

    // Numbers, quoted strings/identifiers.
    if (lineHasContent && needSpace) {
      sb.write(' ');
    }
    sb.write(token.text);
    lineHasContent = true;
    needSpace = true;
    prevToken = token;
  }

  return sb.toString().trimRight();
}

bool _isSqlFunctionName(String upper) {
  return upper == 'COUNT' ||
      upper == 'SUM' ||
      upper == 'AVG' ||
      upper == 'MIN' ||
      upper == 'MAX' ||
      upper == 'COALESCE' ||
      upper == 'CAST';
}

bool _isUnarySqlContext(_SqlToken? prev) {
  if (prev == null) return true;
  if (prev.type == _SqlTokenType.openParen ||
      prev.type == _SqlTokenType.comma ||
      prev.type == _SqlTokenType.operatorToken) {
    return true;
  }
  if (prev.type == _SqlTokenType.word) {
    final String lastWord = prev.upper.split(' ').last;
    return _sqlKeywords.contains(lastWord) &&
        lastWord != 'NULL' &&
        lastWord != 'TRUE' &&
        lastWord != 'FALSE' &&
        lastWord != 'END';
  }
  return false;
}

List<_SqlToken> _mergeCompoundSqlKeywords(List<_SqlToken> tokens) {
  final List<_SqlToken> merged = <_SqlToken>[];
  int i = 0;
  while (i < tokens.length) {
    if (tokens[i].type == _SqlTokenType.word) {
      if (i + 2 < tokens.length &&
          tokens[i + 1].type == _SqlTokenType.word &&
          tokens[i + 2].type == _SqlTokenType.word) {
        final String triUpper =
            '${tokens[i].upper} ${tokens[i + 1].upper} ${tokens[i + 2].upper}';
        if (_sqlCompoundClauses.contains(triUpper)) {
          merged.add(
            _SqlToken(
              _SqlTokenType.word,
              '${tokens[i].text} ${tokens[i + 1].text} ${tokens[i + 2].text}',
            ),
          );
          i += 3;
          continue;
        }
      }
      if (i + 1 < tokens.length && tokens[i + 1].type == _SqlTokenType.word) {
        final String biUpper = '${tokens[i].upper} ${tokens[i + 1].upper}';
        if (_sqlCompoundClauses.contains(biUpper)) {
          merged.add(
            _SqlToken(
              _SqlTokenType.word,
              '${tokens[i].text} ${tokens[i + 1].text}',
            ),
          );
          i += 2;
          continue;
        }
      }
    }
    merged.add(tokens[i]);
    i++;
  }
  return merged;
}

// =============================================================================
// Mock payload generator
// =============================================================================

/// Offline deterministic generator for Lorem Ipsum text and mock JSON payloads.
abstract final class MockPayloadGenerator {
  static const JsonEncoder _prettyJson = JsonEncoder.withIndent('  ');

  /// Supported kinds for [mockJson].
  static const List<String> supportedKinds = <String>[
    'users',
    'products',
    'orders',
    'events',
  ];

  static const String _classicFirstSentence =
      'Lorem ipsum dolor sit amet, consectetur adipiscing elit.';

  static const List<String> _loremWords = <String>[
    'sed',
    'do',
    'eiusmod',
    'tempor',
    'incididunt',
    'ut',
    'labore',
    'et',
    'dolore',
    'magna',
    'aliqua',
    'enim',
    'ad',
    'minim',
    'veniam',
    'quis',
    'nostrud',
    'exercitation',
    'ullamco',
    'laboris',
    'nisi',
    'aliquip',
    'ex',
    'ea',
    'commodo',
    'consequat',
    'duis',
    'aute',
    'irure',
    'in',
    'reprehenderit',
    'voluptate',
    'velit',
    'esse',
    'cillum',
    'fugiat',
    'nulla',
    'pariatur',
    'excepteur',
    'sint',
    'occaecat',
    'cupidatat',
    'non',
    'proident',
    'sunt',
    'culpa',
    'qui',
    'officia',
    'deserunt',
    'mollit',
    'anim',
    'id',
    'est',
    'laborum',
    'curabitur',
    'pretium',
    'tincidunt',
    'lacus',
    'integer',
    'feugiat',
    'scelerisque',
    'varius',
    'morbi',
    'nunc',
    'quam',
    'viverra',
  ];

  /// Generates [paragraphs] paragraphs of Lorem Ipsum text, each containing
  /// [sentencesPerParagraph] sentences.
  static String lorem({
    int paragraphs = 2,
    int sentencesPerParagraph = 4,
    bool classicStart = true,
  }) {
    if (paragraphs <= 0 || sentencesPerParagraph <= 0) return '';
    final int safeParagraphs = paragraphs.clamp(1, 50);
    final int safeSentences = sentencesPerParagraph.clamp(1, 30);

    final List<String> paragraphList = <String>[];
    int wordCursor = 0;

    for (int p = 0; p < safeParagraphs; p++) {
      final List<String> sentences = <String>[];
      for (int s = 0; s < safeSentences; s++) {
        if (p == 0 && s == 0 && classicStart) {
          sentences.add(_classicFirstSentence);
          continue;
        }
        final int length = 8 + ((p * 3 + s * 5) % 6);
        final List<String> words = <String>[];
        for (int w = 0; w < length; w++) {
          words.add(_loremWords[(wordCursor + w) % _loremWords.length]);
        }
        wordCursor = (wordCursor + length + 3) % _loremWords.length;

        final String first = words.first;
        words[0] = '${first[0].toUpperCase()}${first.substring(1)}';
        if (length >= 10) {
          final int commaPos = length ~/ 2;
          words[commaPos] = '${words[commaPos]},';
        }
        sentences.add('${words.join(' ')}.');
      }
      paragraphList.add(sentences.join(' '));
    }
    return paragraphList.join('\n\n');
  }

  /// Generates a formatted JSON array of [count] mock objects for API testing.
  ///
  /// Supported [kind] values: `'users'`, `'products'`, `'orders'`, `'events'`.
  static String mockJson({required String kind, int count = 3}) {
    final String normalized = kind.trim().toLowerCase();
    if (!supportedKinds.contains(normalized)) {
      throw ArgumentError.value(
        kind,
        'kind',
        'Unsupported mock JSON kind. Expected one of: ${supportedKinds.join(', ')}.',
      );
    }
    if (count <= 0) return '[]';
    final int safeCount = count.clamp(1, 100);

    final List<Map<String, Object?>> items = switch (normalized) {
      'users' => _buildMockUsers(safeCount),
      'products' => _buildMockProducts(safeCount),
      'orders' => _buildMockOrders(safeCount),
      'events' => _buildMockEvents(safeCount),
      _ => const <Map<String, Object?>>[],
    };

    return _prettyJson.convert(items);
  }

  static List<Map<String, Object?>> _buildMockUsers(int count) {
    const List<String> firstNames = <String>[
      'Ada',
      'Aarav',
      'Maya',
      'Liam',
      'Zara',
      'Noah',
    ];
    const List<String> lastNames = <String>[
      'Lovelace',
      'Sharma',
      'Lin',
      'Patel',
      'Chen',
      'Diaz',
    ];
    const List<String> roles = <String>['admin', 'editor', 'viewer', 'developer'];

    return List<Map<String, Object?>>.generate(count, (int i) {
      final String first = firstNames[i % firstNames.length];
      final String last = lastNames[(i * 2) % lastNames.length];
      final String slug = '${first.toLowerCase()}.${last.toLowerCase()}';
      return <String, Object?>{
        'id': 'usr_${(1001 + i).toString()}',
        'name': '$first $last',
        'email': '$slug${i >= firstNames.length ? i + 1 : ''}@example.com',
        'role': roles[i % roles.length],
        'active': i % 4 != 3,
        'createdAt': DateTime.utc(2026, 1, 10 + (i % 18), 9 + (i % 12))
            .toIso8601String(),
      };
    });
  }

  static List<Map<String, Object?>> _buildMockProducts(int count) {
    const List<String> titles = <String>[
      'Mechanical Keyboard',
      'USB-C Docking Hub',
      'Studio Monitor Stand',
      'Noise-Cancelling Headset',
      'Ergonomic Mouse',
      '4K Webcam Pro',
    ];
    const List<String> categories = <String>[
      'peripherals',
      'accessories',
      'audio',
      'workspace',
    ];

    return List<Map<String, Object?>>.generate(count, (int i) {
      final double price = double.parse((29.99 + (i * 24.5)).toStringAsFixed(2));
      return <String, Object?>{
        'id': 'prd_${(2001 + i).toString()}',
        'sku': 'SKU-${(410 + i * 7).toString()}',
        'name': titles[i % titles.length],
        'category': categories[i % categories.length],
        'price': price,
        'currency': 'USD',
        'inStock': i % 5 != 4,
        'stockCount': i % 5 == 4 ? 0 : 12 + (i * 5),
      };
    });
  }

  static List<Map<String, Object?>> _buildMockOrders(int count) {
    const List<String> statuses = <String>[
      'paid',
      'processing',
      'shipped',
      'delivered',
    ];

    return List<Map<String, Object?>>.generate(count, (int i) {
      final int qty = (i % 3) + 1;
      final double unitPrice = double.parse(
        (19.50 + (i * 12.25)).toStringAsFixed(2),
      );
      final double total = double.parse((qty * unitPrice).toStringAsFixed(2));
      return <String, Object?>{
        'orderId': 'ord_${(5001 + i).toString()}',
        'userId': 'usr_${(1001 + (i % 4)).toString()}',
        'status': statuses[i % statuses.length],
        'currency': 'USD',
        'total': total,
        'items': <Map<String, Object?>>[
          <String, Object?>{
            'sku': 'SKU-${(410 + (i % 5) * 7).toString()}',
            'quantity': qty,
            'unitPrice': unitPrice,
          },
        ],
        'placedAt': DateTime.utc(2026, 2, 1 + (i % 25), 14, (i * 11) % 60)
            .toIso8601String(),
      };
    });
  }

  static List<Map<String, Object?>> _buildMockEvents(int count) {
    const List<String> types = <String>[
      'user.signed_in',
      'request.completed',
      'collection.updated',
      'token.refreshed',
    ];
    const List<String> sources = <String>[
      'api-gateway',
      'auth-service',
      'mobile-client',
      'sync-worker',
    ];

    return List<Map<String, Object?>>.generate(count, (int i) {
      return <String, Object?>{
        'eventId': 'evt_${(9001 + i).toString()}',
        'type': types[i % types.length],
        'source': sources[i % sources.length],
        'timestamp': DateTime.utc(2026, 3, 5, 10 + (i % 10), (i * 7) % 60)
            .toIso8601String(),
        'actor': 'usr_${(1001 + (i % 3)).toString()}',
        'metadata': <String, Object?>{
          'durationMs': 24 + (i * 17),
          'statusCode': i % 6 == 5 ? 429 : 200,
        },
      };
    });
  }
}

// =============================================================================
// Text encoding & code point inspection
// =============================================================================

/// Detailed Unicode scalar, UTF-8, and UTF-16 inspection entry for a character.
class CodePointEntry {
  /// Creates a code point inspection record.
  const CodePointEntry({
    required this.char,
    required this.codePointHex,
    required this.utf8Hex,
    required this.utf16Units,
  });

  /// The Unicode scalar character.
  final String char;

  /// Unicode code point formatted as `U+XXXX` (or `U+XXXXX` for > BMP).
  final String codePointHex;

  /// Space-separated uppercase UTF-8 byte hex values (e.g. `F0 9F 98 80`).
  final String utf8Hex;

  /// Space-separated uppercase 16-bit UTF-16 code units (e.g. `D83D DE00`).
  final String utf16Units;
}

/// Pure-Dart helpers for binary UTF-8, Unicode escapes, and code point inspection.
abstract final class TextEncodingTools {
  /// Converts [text] into UTF-8 8-bit binary strings.
  static String textToBinary(String text, {bool spaceSeparated = true}) {
    if (text.isEmpty) return '';
    final List<int> bytes = utf8.encode(text);
    final Iterable<String> bits = bytes.map(
      (int b) => b.toRadixString(2).padLeft(8, '0'),
    );
    return bits.join(spaceSeparated ? ' ' : '');
  }

  /// Decodes space-separated or raw contiguous 8-bit binary bytes into UTF-8 text.
  static ExtraFormatResult binaryToText(String binary) {
    final String trimmed = binary.trim();
    if (trimmed.isEmpty) {
      return const ExtraFormatResult.err('Enter binary bits to decode.');
    }

    final List<String> rawGroups = trimmed.split(RegExp(r'\s+'));
    final List<int> bytes = <int>[];

    for (final String group in rawGroups) {
      if (group.isEmpty) continue;
      for (int i = 0; i < group.length; i++) {
        final String bit = group[i];
        if (bit != '0' && bit != '1') {
          return const ExtraFormatResult.err(
            'Binary input may only contain 0, 1, and whitespace.',
          );
        }
      }
      if (group.length % 8 != 0) {
        return ExtraFormatResult.err(
          'Binary bytes must be 8-bit aligned (found ${group.length} bits in "$group").',
        );
      }
      for (int i = 0; i < group.length; i += 8) {
        bytes.add(int.parse(group.substring(i, i + 8), radix: 2));
      }
    }

    try {
      return ExtraFormatResult.ok(utf8.decode(bytes));
    } on FormatException {
      return const ExtraFormatResult.err(
        'Decoded bytes do not form a valid UTF-8 sequence.',
      );
    }
  }

  /// Escapes [text] into `\uXXXX` and `\u{XXXXX}` Unicode escape sequences.
  ///
  /// When [escapeAll] is `false`, printable ASCII (`0x20..0x7E`) characters are
  /// preserved verbatim while non-ASCII and control characters are escaped.
  static String textToUnicode(String text, {bool escapeAll = false}) {
    if (text.isEmpty) return '';
    final StringBuffer sb = StringBuffer();
    for (final int rune in text.runes) {
      if (!escapeAll && rune >= 0x20 && rune <= 0x7E) {
        sb.writeCharCode(rune);
      } else if (rune <= 0xFFFF) {
        sb.write('\\u${rune.toRadixString(16).toUpperCase().padLeft(4, '0')}');
      } else {
        sb.write('\\u{${rune.toRadixString(16).toUpperCase()}}');
      }
    }
    return sb.toString();
  }

  /// Decodes `\uXXXX` (including UTF-16 surrogate pairs) and `\u{...}` escapes.
  static ExtraFormatResult unicodeToText(String input) {
    if (input.isEmpty) {
      return const ExtraFormatResult.ok('');
    }
    final StringBuffer sb = StringBuffer();
    int i = 0;

    while (i < input.length) {
      if (input.startsWith(r'\u', i)) {
        if (i + 2 < input.length && input[i + 2] == '{') {
          final int close = input.indexOf('}', i + 3);
          if (close == -1) {
            return ExtraFormatResult.err(
              'Unterminated \\u{...} escape at index $i.',
            );
          }
          final String hex = input.substring(i + 3, close);
          if (hex.isEmpty || hex.length > 6) {
            return ExtraFormatResult.err(
              'Invalid \\u{$hex} escape at index $i.',
            );
          }
          final int? cp = int.tryParse(hex, radix: 16);
          if (cp == null || cp < 0 || cp > 0x10FFFF || _isSurrogate(cp)) {
            return ExtraFormatResult.err(
              'Invalid Unicode scalar \\u{$hex} at index $i.',
            );
          }
          sb.writeCharCode(cp);
          i = close + 1;
          continue;
        }

        if (i + 6 > input.length) {
          return ExtraFormatResult.err(
            'Incomplete \\uXXXX escape at index $i.',
          );
        }
        final String hex4 = input.substring(i + 2, i + 6);
        final int? unit = int.tryParse(hex4, radix: 16);
        if (unit == null) {
          return ExtraFormatResult.err(
            'Invalid hex digits in \\u$hex4 at index $i.',
          );
        }

        if (_isHighSurrogate(unit)) {
          if (i + 12 <= input.length &&
              input.startsWith(r'\u', i + 6) &&
              input[i + 8] != '{') {
            final String lowHex = input.substring(i + 8, i + 12);
            final int? lowUnit = int.tryParse(lowHex, radix: 16);
            if (lowUnit != null && _isLowSurrogate(lowUnit)) {
              final int combined =
                  0x10000 + ((unit - 0xD800) << 10) + (lowUnit - 0xDC00);
              sb.writeCharCode(combined);
              i += 12;
              continue;
            }
          }
          return ExtraFormatResult.err(
            'Unpaired high UTF-16 surrogate \\u$hex4 at index $i.',
          );
        }

        if (_isLowSurrogate(unit)) {
          return ExtraFormatResult.err(
            'Unpaired low UTF-16 surrogate \\u$hex4 at index $i.',
          );
        }

        sb.writeCharCode(unit);
        i += 6;
        continue;
      }

      sb.write(input[i]);
      i++;
    }

    return ExtraFormatResult.ok(sb.toString());
  }

  /// Inspects each Unicode scalar in [text], returning code point, UTF-8, and
  /// UTF-16 details.
  static List<CodePointEntry> inspectCodePoints(String text) {
    final List<CodePointEntry> entries = <CodePointEntry>[];
    for (final int rune in text.runes) {
      final String ch = String.fromCharCode(rune);
      final String codePointHex =
          'U+${rune.toRadixString(16).toUpperCase().padLeft(4, '0')}';
      final String utf8Hex = utf8
          .encode(ch)
          .map((int b) => b.toRadixString(16).toUpperCase().padLeft(2, '0'))
          .join(' ');
      final String utf16Units = ch.codeUnits
          .map((int u) => u.toRadixString(16).toUpperCase().padLeft(4, '0'))
          .join(' ');
      entries.add(
        CodePointEntry(
          char: ch,
          codePointHex: codePointHex,
          utf8Hex: utf8Hex,
          utf16Units: utf16Units,
        ),
      );
    }
    return entries;
  }

  static bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;

  static bool _isLowSurrogate(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;

  static bool _isSurrogate(int cp) => cp >= 0xD800 && cp <= 0xDFFF;
}
