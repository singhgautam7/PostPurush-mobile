import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/api_request.dart';
import '../../core/models/explore_api.dart';
import '../../core/models/http_method.dart';
import '../../core/models/key_value.dart';
import '../../core/providers.dart';
import '../../core/util/ids.dart';

/// Loads and filters the bundled public API catalogue (`assets/data/explore_apis.json`).
class ExploreRepository {
  const ExploreRepository();

  static const String assetPath = 'assets/data/explore_apis.json';

  Future<List<ExploreApi>> load() async {
    final String raw = await rootBundle.loadString(assetPath);
    return compute(_decode, raw);
  }

  static List<ExploreApi> _decode(String raw) {
    final Object? decoded = jsonDecode(raw);
    final Object? apis = decoded is Map<String, Object?>
        ? decoded['apis']
        : decoded;
    if (apis is! List<Object?>) return const <ExploreApi>[];
    final List<ExploreApi> out = <ExploreApi>[];
    for (final Object? entry in apis) {
      if (entry is Map<String, Object?>) {
        out.add(ExploreApi.fromJson(entry));
      } else if (entry is Map) {
        out.add(ExploreApi.fromJson(entry.cast<String, Object?>()));
      }
    }
    return out;
  }
}

final Provider<ExploreRepository> exploreRepositoryProvider =
    Provider<ExploreRepository>((Ref ref) => const ExploreRepository());

final FutureProvider<List<ExploreApi>> exploreApisProvider =
    FutureProvider<List<ExploreApi>>(
      (Ref ref) => ref.watch(exploreRepositoryProvider).load(),
    );

final Provider<List<ExploreCategory>> exploreCategoriesProvider =
    Provider<List<ExploreCategory>>((Ref ref) {
      final List<ExploreApi> apis =
          ref.watch(exploreApisProvider).value ?? const <ExploreApi>[];
      final Map<String, List<ExploreApi>> grouped =
          <String, List<ExploreApi>>{};
      for (final ExploreApi api in apis) {
        (grouped[api.category] ??= <ExploreApi>[]).add(api);
      }
      final List<ExploreCategory> out = <ExploreCategory>[
        for (final MapEntry<String, List<ExploreApi>> e in grouped.entries)
          ExploreCategory(
            name: e.key,
            total: e.value.length,
            noAuth: e.value.where((ExploreApi a) => a.auth == ApiAuth.none).length,
          ),
      ]..sort((ExploreCategory a, ExploreCategory b) => a.name.compareTo(b.name));
      return out;
    });

/// Active Explore filter state across Tab 2 (`ExploreScreen`) and
/// `ExploreCategoryScreen`.
class ExploreFilters {
  const ExploreFilters({
    this.httpsOnly = false,
    this.readyOnly = false,
    this.queryMethodOnly = false,
    this.writesOnly = false,
    this.savedOnly = false,
    this.auths = const <ApiAuth>{},
    this.category,
    this.query = '',
  });

  final bool httpsOnly;
  final bool readyOnly;
  final bool queryMethodOnly;
  final bool writesOnly;
  final bool savedOnly;
  final Set<ApiAuth> auths;
  final String? category;
  final String query;

  bool get hasChips =>
      httpsOnly ||
      readyOnly ||
      queryMethodOnly ||
      writesOnly ||
      savedOnly ||
      auths.isNotEmpty ||
      category != null;

  bool get any => hasChips || query.isNotEmpty;

  ExploreFilters copyWith({
    bool? httpsOnly,
    bool? readyOnly,
    bool? queryMethodOnly,
    bool? writesOnly,
    bool? savedOnly,
    Set<ApiAuth>? auths,
    String? category,
    bool clearCategory = false,
    String? query,
  }) => ExploreFilters(
    httpsOnly: httpsOnly ?? this.httpsOnly,
    readyOnly: readyOnly ?? this.readyOnly,
    queryMethodOnly: queryMethodOnly ?? this.queryMethodOnly,
    writesOnly: writesOnly ?? this.writesOnly,
    savedOnly: savedOnly ?? this.savedOnly,
    auths: auths ?? this.auths,
    category: clearCategory ? null : (category ?? this.category),
    query: query ?? this.query,
  );

  bool accepts(ExploreApi api, {Set<String> savedUrls = const <String>{}}) {
    if (category != null && api.category != category) return false;
    if (readyOnly && (api.auth != ApiAuth.none || !api.https)) return false;
    if (httpsOnly && !api.https) return false;
    if (auths.isNotEmpty && !auths.contains(api.auth)) return false;
    if (queryMethodOnly &&
        !api.samples.any((ApiSample s) => s.method == HttpMethod.query)) {
      return false;
    }
    if (writesOnly && !api.hasWrites) return false;
    if (savedOnly && !savedUrls.contains(requestFrom(api).url)) {
      return false;
    }
    return api.matches(query);
  }

  ExploreFilters without({
    bool? https,
    bool? ready,
    bool? queryMethod,
    bool? writes,
    bool? saved,
    ApiAuth? auth,
    bool dropCategory = false,
    bool query = false,
  }) => ExploreFilters(
    httpsOnly: https == true ? false : httpsOnly,
    readyOnly: ready == true ? false : readyOnly,
    queryMethodOnly: queryMethod == true ? false : queryMethodOnly,
    writesOnly: writes == true ? false : writesOnly,
    savedOnly: saved == true ? false : savedOnly,
    auths: auth == null ? auths : (<ApiAuth>{...auths}..remove(auth)),
    category: dropCategory ? null : category,
    query: query ? '' : this.query,
  );
}

class ExploreFiltersController extends Notifier<ExploreFilters> {
  @override
  ExploreFilters build() => const ExploreFilters();

  void toggleHttps() => state = state.copyWith(httpsOnly: !state.httpsOnly);

  void toggleReady() => state = state.copyWith(readyOnly: !state.readyOnly);

  void toggleQueryMethod() =>
      state = state.copyWith(queryMethodOnly: !state.queryMethodOnly);

  void toggleWrites() => state = state.copyWith(writesOnly: !state.writesOnly);

  void toggleSaved() => state = state.copyWith(savedOnly: !state.savedOnly);

  void toggleAuth(ApiAuth auth) {
    final Set<ApiAuth> next = <ApiAuth>{...state.auths};
    next.contains(auth) ? next.remove(auth) : next.add(auth);
    state = state.copyWith(auths: next);
  }

  void toggleCategory(String name) {
    if (state.category == name) {
      state = state.copyWith(clearCategory: true);
    } else {
      state = state.copyWith(category: name);
    }
  }

  void setQuery(String query) => state = state.copyWith(query: query);

  void clear() => state = const ExploreFilters();

  void replace(ExploreFilters filters) => state = filters;
}

final NotifierProvider<ExploreFiltersController, ExploreFilters>
exploreFiltersProvider =
    NotifierProvider<ExploreFiltersController, ExploreFilters>(
      ExploreFiltersController.new,
    );

/// Set of URLs saved in local Collections for O(1) Explore filter matching.
final Provider<Set<String>> savedRequestUrlsProvider = Provider<Set<String>>((
  Ref ref,
) {
  final List<ApiRequest> list =
      ref.watch(requestsProvider).value ?? const <ApiRequest>[];
  return <String>{for (final ApiRequest r in list) r.url};
});

/// Converts an [ExploreApi] and chosen [sample] into an unsaved [ApiRequest]
/// ready to open and send in the workspace.
ApiRequest requestFrom(ExploreApi api, {ApiSample? sample}) {
  final ApiSample chosen =
      sample ?? (api.samples.isEmpty ? const ApiSample() : api.samples.first);
  final String base = api.baseUrl.startsWith('http')
      ? api.baseUrl
      : 'https://${api.baseUrl}';
  final String path = chosen.path;
  final String url = path.isEmpty
      ? base
      : '${base.endsWith('/') ? base.substring(0, base.length - 1) : base}'
            '${path.startsWith('/') ? '' : '/'}$path';
  final DateTime now = DateTime.now();
  return ApiRequest(
    id: newId(),
    name: chosen.description.isEmpty ? api.name : chosen.description,
    description: api.description,
    method: chosen.method,
    url: url,
    params: _paramsOf(url),
    headers: <KeyValueRow>[
      for (final MapEntry<String, String> h in chosen.headers.entries)
        KeyValueRow(id: newId(), key: h.key, value: h.value),
    ],
    body: chosen.body,
    bodyType: chosen.method.sendsBody || chosen.body.isNotEmpty
        ? BodyType.json
        : BodyType.none,
    createdAt: now,
    updatedAt: now,
  );
}

List<KeyValueRow> _paramsOf(String url) {
  final Uri? uri = Uri.tryParse(url);
  if (uri == null || uri.queryParameters.isEmpty) return const <KeyValueRow>[];
  return <KeyValueRow>[
    for (final MapEntry<String, String> e in uri.queryParameters.entries)
      KeyValueRow(id: newId(), key: e.key, value: e.value),
  ];
}
