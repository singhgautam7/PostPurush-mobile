import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/settings/settings_controller.dart';

enum HomeWidgetId {
  openRequests(
    id: 'open_requests',
    title: 'Open requests',
    subtitle: 'Switch or close workspace drafts in one tap',
    icon: Icons.tab_rounded,
    defaultEnabled: true,
    dataGated: true,
  ),
  quickActions(
    id: 'quick_actions',
    title: 'Quick actions',
    subtitle: 'New request, paste cURL, or random public API',
    icon: Icons.bolt_rounded,
    defaultEnabled: true,
  ),
  apiOfTheDay(
    id: 'api_of_the_day',
    title: 'API of the day',
    subtitle: 'Daily offline sample from the Explore directory',
    icon: Icons.auto_awesome_rounded,
    defaultEnabled: true,
  ),
  folders(
    id: 'folders',
    title: 'Folders & Requests',
    subtitle: 'Recent collections with shortcut to view all',
    icon: Icons.folder_outlined,
    defaultEnabled: true,
  ),
  activeEnvironment(
    id: 'active_env',
    title: 'Active environment',
    subtitle: 'Current variables and quick switcher',
    icon: Icons.public_rounded,
    defaultEnabled: true,
  ),
  networkSpeed(
    id: 'network_speed',
    title: 'Network & Speed',
    subtitle: 'Link status, proxy, DNS/TLS, and speed test',
    icon: Icons.speed_rounded,
    defaultEnabled: true,
  ),
  devTools(
    id: 'dev_tools',
    title: 'Dev tools',
    subtitle: 'JWT decoder, JSON formatter, hash & codecs',
    icon: Icons.handyman_outlined,
    defaultEnabled: false,
  ),
  recentHistory(
    id: 'recent_history',
    title: 'Recent history',
    subtitle: 'Latest request executions (hidden by default)',
    icon: Icons.history_rounded,
    defaultEnabled: false,
  );

  const HomeWidgetId({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.defaultEnabled,
    this.dataGated = false,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool defaultEnabled;
  final bool dataGated;

  static HomeWidgetId? byId(String raw) {
    for (final HomeWidgetId v in HomeWidgetId.values) {
      if (v.id == raw) return v;
    }
    return null;
  }
}

@immutable
class HomeWidgetPreference {
  const HomeWidgetPreference({required this.id, required this.enabled});

  final HomeWidgetId id;
  final bool enabled;

  HomeWidgetPreference copyWith({bool? enabled}) =>
      HomeWidgetPreference(id: id, enabled: enabled ?? this.enabled);
}

class HomeWidgetsNotifier extends Notifier<List<HomeWidgetPreference>> {
  static const String kPrefKey = 'home.widgets';

  static List<HomeWidgetPreference> defaults() => <HomeWidgetPreference>[
    for (final HomeWidgetId id in HomeWidgetId.values)
      HomeWidgetPreference(id: id, enabled: id.defaultEnabled),
  ];

  @override
  List<HomeWidgetPreference> build() {
    final SharedPreferences prefs = ref.watch(prefsProvider);
    final String? raw = prefs.getString(kPrefKey);
    if (raw == null || raw.isEmpty) return defaults();
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List<Object?>) return defaults();
      final List<HomeWidgetPreference> out = <HomeWidgetPreference>[];
      final Set<HomeWidgetId> seen = <HomeWidgetId>{};
      for (final Object? entry in decoded) {
        if (entry is Map) {
          final HomeWidgetId? id = HomeWidgetId.byId(entry['id'] as String? ?? '');
          if (id != null && seen.add(id)) {
            out.add(
              HomeWidgetPreference(
                id: id,
                enabled: entry['enabled'] as bool? ?? id.defaultEnabled,
              ),
            );
          }
        }
      }
      for (final HomeWidgetId id in HomeWidgetId.values) {
        if (!seen.contains(id)) {
          out.add(HomeWidgetPreference(id: id, enabled: id.defaultEnabled));
        }
      }
      if (!out.any((HomeWidgetPreference p) => p.enabled)) {
        return defaults();
      }
      return out;
    } catch (_) {
      return defaults();
    }
  }

  Future<void> saveAll(List<HomeWidgetPreference> next) async {
    if (!next.any((HomeWidgetPreference p) => p.enabled)) return;
    state = List<HomeWidgetPreference>.unmodifiable(next);
    final SharedPreferences prefs = ref.read(prefsProvider);
    await prefs.setString(
      kPrefKey,
      jsonEncode(<Map<String, Object?>>[
        for (final HomeWidgetPreference p in next)
          <String, Object?>{'id': p.id.id, 'enabled': p.enabled},
      ]),
    );
  }

  Future<void> resetToDefaults() => saveAll(defaults());
}

final NotifierProvider<HomeWidgetsNotifier, List<HomeWidgetPreference>>
homeWidgetsProvider =
    NotifierProvider<HomeWidgetsNotifier, List<HomeWidgetPreference>>(
      HomeWidgetsNotifier.new,
    );
