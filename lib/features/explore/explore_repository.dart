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
    this.auths = const <ApiAuth>{},
    this.methods = const <HttpMethod>{},
    this.category,
    this.query = '',
  });

  final bool httpsOnly;
  final Set<ApiAuth> auths;

  /// Selected HTTP methods. An empty set or full set means all methods are
  /// selected (default state).
  final Set<HttpMethod> methods;
  final String? category;
  final String query;

  bool get hasMethodFilter =>
      methods.isNotEmpty && methods.length < HttpMethod.values.length;

  Set<HttpMethod> get effectiveMethods => hasMethodFilter
      ? methods
      : Set<HttpMethod>.from(HttpMethod.values);

  bool get hasChips =>
      httpsOnly ||
      auths.isNotEmpty ||
      hasMethodFilter ||
      category != null;

  bool get any => hasChips || query.isNotEmpty;

  ExploreFilters copyWith({
    bool? httpsOnly,
    Set<ApiAuth>? auths,
    Set<HttpMethod>? methods,
    String? category,
    bool clearCategory = false,
    String? query,
  }) => ExploreFilters(
    httpsOnly: httpsOnly ?? this.httpsOnly,
    auths: auths ?? this.auths,
    methods: methods ?? this.methods,
    category: clearCategory ? null : (category ?? this.category),
    query: query ?? this.query,
  );

  bool accepts(ExploreApi api, {Set<String> savedUrls = const <String>{}}) {
    if (category != null && api.category != category) return false;
    if (httpsOnly && !api.https) return false;
    if (auths.isNotEmpty && !auths.contains(api.auth)) return false;
    if (hasMethodFilter) {
      final Iterable<HttpMethod> apiMethods = api.samples.isEmpty
          ? const <HttpMethod>[HttpMethod.get]
          : api.samples.map((ApiSample s) => s.method);
      if (!apiMethods.any(methods.contains)) return false;
    }
    return api.matches(query);
  }

  ExploreFilters without({
    bool? https,
    ApiAuth? auth,
    bool dropMethods = false,
    bool dropCategory = false,
    bool query = false,
  }) => ExploreFilters(
    httpsOnly: https == true ? false : httpsOnly,
    auths: auth == null ? auths : (<ApiAuth>{...auths}..remove(auth)),
    methods: dropMethods ? const <HttpMethod>{} : methods,
    category: dropCategory ? null : category,
    query: query ? '' : this.query,
  );
}

class ExploreFiltersController extends Notifier<ExploreFilters> {
  @override
  ExploreFilters build() => const ExploreFilters();

  void toggleHttps() => state = state.copyWith(httpsOnly: !state.httpsOnly);

  void toggleAuth(ApiAuth auth) {
    final Set<ApiAuth> next = <ApiAuth>{...state.auths};
    next.contains(auth) ? next.remove(auth) : next.add(auth);
    state = state.copyWith(auths: next);
  }

  void setMethods(Set<HttpMethod> picked) {
    final Set<HttpMethod> normalized = picked.length >= HttpMethod.values.length
        ? const <HttpMethod>{}
        : Set<HttpMethod>.unmodifiable(picked);
    state = state.copyWith(methods: normalized);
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
