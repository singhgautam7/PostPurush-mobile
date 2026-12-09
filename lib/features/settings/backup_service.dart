import 'dart:convert';

import '../../core/http/curl_parser.dart';
import '../../core/models/api_request.dart';
import '../../core/models/environment.dart';
import '../../core/models/folder.dart';
import '../../core/models/http_method.dart';
import '../../core/models/key_value.dart';
import '../../core/util/ids.dart';

class BackupPayload {
  const BackupPayload({
    required this.folders,
    required this.requests,
    required this.environments,
  });

  final List<Folder> folders;
  final List<ApiRequest> requests;
  final List<Environment> environments;
}

class ImportOutcome {
  const ImportOutcome({
    required this.payload,
    required this.formatLabel,
  });

  final BackupPayload payload;
  final String formatLabel;
}

/// Pure-Dart serialization and import parser for PostPurush backups,
/// Postman Collection v2.1 exports, and batch cURL files.
abstract final class BackupService {
  static String encodePostPurushJson({
    required List<Folder> folders,
    required List<ApiRequest> requests,
    required List<Environment> environments,
    bool stripSecrets = true,
  }) {
    final List<Map<String, Object?>> envJson = <Map<String, Object?>>[
      for (final Environment env in environments)
        env
            .copyWith(
              variables: <KeyValueRow>[
                for (final KeyValueRow v in env.variables)
                  if (stripSecrets && v.secret)
                    v.copyWith(value: '')
                  else
                    v,
              ],
            )
            .toJson(),
    ];

    final Map<String, Object?> doc = <String, Object?>{
      'format': 'postpurush-backup',
      'version': 1,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'folders': <Map<String, Object?>>[
        for (final Folder f in folders) f.toJson(),
      ],
      'requests': <Map<String, Object?>>[
        for (final ApiRequest r in requests) r.toJson(),
      ],
      'environments': envJson,
    };
    return const JsonEncoder.withIndent('  ').convert(doc);
  }

  /// Auto-detects PostPurush backup JSON, Postman Collection v2.1 JSON, or
  /// plain-text batch cURL lines.
  static ImportOutcome parseImportText(String rawText) {
    final String trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('File is empty.');
    }

    if (trimmed.startsWith('{')) {
      final Object? decoded = jsonDecode(trimmed);
      if (decoded is Map<String, Object?>) {
        if (decoded['format'] == 'postpurush-backup' ||
            decoded.containsKey('requests')) {
          return ImportOutcome(
            payload: _parsePostPurushBackup(decoded),
            formatLabel: 'PostPurush backup',
          );
        }
        if (decoded['info'] is Map && decoded['item'] is List) {
          return ImportOutcome(
            payload: _parsePostmanCollection(decoded),
            formatLabel: 'Postman v2.1 collection',
          );
        }
      }
      throw const FormatException('Unrecognized JSON export structure.');
    }

    final BackupPayload curlBatch = _parseCurlBatch(trimmed);
    if (curlBatch.requests.isNotEmpty) {
      return ImportOutcome(
        payload: curlBatch,
        formatLabel: 'cURL commands',
      );
    }

    throw const FormatException(
      'File is not a PostPurush backup, Postman v2.1 collection, or cURL list.',
    );
  }

  static BackupPayload _parsePostPurushBackup(Map<String, Object?> doc) {
    final List<Folder> folders = <Folder>[];
    final List<ApiRequest> requests = <ApiRequest>[];
    final List<Environment> envs = <Environment>[];

    final Object? rawFolders = doc['folders'];
    if (rawFolders is List) {
      for (final Object? entry in rawFolders) {
        if (entry is Map) {
          try {
            folders.add(Folder.fromJson(entry.cast<String, Object?>()));
          } catch (_) {
            // Skip malformed folder records instead of aborting the batch.
          }
        }
      }
    }
    final Object? rawRequests = doc['requests'];
    if (rawRequests is List) {
      for (final Object? entry in rawRequests) {
        if (entry is Map) {
          try {
            requests.add(ApiRequest.fromJson(entry.cast<String, Object?>()));
          } catch (_) {
            // Skip malformed request records instead of aborting the batch.
          }
        }
      }
    }
    final Object? rawEnvs = doc['environments'];
    if (rawEnvs is List) {
      for (final Object? entry in rawEnvs) {
        if (entry is Map) {
          try {
            envs.add(Environment.fromJson(entry.cast<String, Object?>()));
          } catch (_) {
            // Skip malformed environment records instead of aborting the batch.
          }
        }
      }
    }
    return BackupPayload(
      folders: folders,
      requests: requests,
      environments: envs,
    );
  }

  static BackupPayload _parsePostmanCollection(Map<String, Object?> doc) {
    final Map<Object?, Object?> info = doc['info']! as Map<Object?, Object?>;
    final String colName = '${info['name'] ?? 'Imported Postman'}'.trim();
    final List<Folder> folders = <Folder>[];
    final List<ApiRequest> requests = <ApiRequest>[];
    final Folder root = Folder(
      id: newId(),
      name: colName.isEmpty ? 'Imported Postman' : colName,
      order: 0,
    );
    folders.add(root);

    void walkItems(List<Object?> items, String parentFolderId) {
      for (final Object? item in items) {
        if (item is! Map) continue;
        final String name = '${item['name'] ?? 'Untitled'}'.trim();
        final Object? subItems = item['item'];
        if (subItems is List) {
          final Folder sub = Folder(
            id: newId(),
            name: name.isEmpty ? 'Folder' : name,
            parentId: parentFolderId,
            order: folders.length,
          );
          folders.add(sub);
          walkItems(subItems, sub.id);
          continue;
        }
        final Object? reqRaw = item['request'];
        if (reqRaw is! Map) continue;
        final HttpMethod method =
            HttpMethod.parse('${reqRaw['method'] ?? 'GET'}');

        String urlStr = '';
        final List<KeyValueRow> params = <KeyValueRow>[];
        final Object? rawUrl = reqRaw['url'];
        if (rawUrl is String) {
          urlStr = rawUrl;
        } else if (rawUrl is Map) {
          urlStr = '${rawUrl['raw'] ?? ''}';
          final Object? qList = rawUrl['query'];
          if (qList is List) {
            for (final Object? q in qList) {
              if (q is Map) {
                params.add(
                  KeyValueRow(
                    id: newId(),
                    key: '${q['key'] ?? ''}',
                    value: '${q['value'] ?? ''}',
                    enabled: q['disabled'] != true,
                  ),
                );
              }
            }
          }
        }

        final List<KeyValueRow> headers = <KeyValueRow>[];
        final Object? hList = reqRaw['header'];
        if (hList is List) {
          for (final Object? h in hList) {
            if (h is Map) {
              headers.add(
                KeyValueRow(
                  id: newId(),
                  key: '${h['key'] ?? ''}',
                  value: '${h['value'] ?? ''}',
                  enabled: h['disabled'] != true,
                ),
              );
            }
          }
        }

        String bodyText = '';
        BodyType bodyType = BodyType.none;
        final Object? rawBody = reqRaw['body'];
        if (rawBody is Map) {
          final String mode = '${rawBody['mode'] ?? ''}';
          if (mode == 'raw') {
            bodyText = '${rawBody['raw'] ?? ''}';
            bodyType =
                bodyText.trimLeft().startsWith('{') ||
                    bodyText.trimLeft().startsWith('[')
                ? BodyType.json
                : BodyType.raw;
          }
        }

        final DateTime now = DateTime.now();
        requests.add(
          ApiRequest(
            id: newId(),
            name: name.isEmpty ? urlStr : name,
            method: method,
            url: urlStr,
            params: params,
            headers: headers,
            body: bodyText,
            bodyType: bodyType,
            folderId: parentFolderId,
            createdAt: now,
            updatedAt: now,
            order: requests.length,
          ),
        );
      }
    }

    walkItems(doc['item']! as List<Object?>, root.id);
    return BackupPayload(
      folders: folders,
      requests: requests,
      environments: const <Environment>[],
    );
  }

  static BackupPayload _parseCurlBatch(String raw) {
    final List<String> chunks = <String>[];
    final StringBuffer cur = StringBuffer();
    for (final String line in const LineSplitter().convert(raw)) {
      if (CurlParser.looksLikeCurl(line) && cur.isNotEmpty) {
        chunks.add(cur.toString());
        cur.clear();
      }
      cur.writeln(line);
    }
    if (cur.isNotEmpty) chunks.add(cur.toString());

    final List<ApiRequest> requests = <ApiRequest>[];
    final Folder folder = Folder(id: newId(), name: 'Imported cURL', order: 0);
    for (final String cmd in chunks) {
      final ApiRequest? parsed = CurlParser.parse(cmd, id: newId());
      if (parsed != null) {
        requests.add(
          parsed.copyWith(folderId: folder.id, order: requests.length),
        );
      }
    }
    return BackupPayload(
      folders: requests.isEmpty ? const <Folder>[] : <Folder>[folder],
      requests: requests,
      environments: const <Environment>[],
    );
  }
}
