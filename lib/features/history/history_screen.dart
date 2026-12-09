import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/history_entry.dart';
import '../../core/models/http_method.dart';
import '../../core/motion/motion.dart';
import '../../core/providers.dart';
import '../../core/routing/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/util/format.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_icon_button.dart';
import '../../core/widgets/app_menu.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/chips.dart';
import '../../core/widgets/fields.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/states.dart';
import '../settings/settings_controller.dart';
import '../workspace/workspace_controller.dart';
import 'response_diff_sheet.dart';

/// Board 5.1 and 5.2. Tap a row to reopen the request exactly as it was sent,
/// with its response. Resend runs it again straight away.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final TextEditingController _search = TextEditingController();
  StatusBand _band = StatusBand.all;
  HttpMethod? _method;
  HistoryEntry? _compareBase;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickCompareFor(HistoryEntry entry, List<HistoryEntry> pool) async {
    if (_compareBase != null && _compareBase!.id != entry.id) {
      final HistoryEntry base = _compareBase!;
      setState(() => _compareBase = null);
      final HistoryEntry older = base.sentAt.isBefore(entry.sentAt)
          ? base
          : entry;
      final HistoryEntry newer = identical(older, base) ? entry : base;
      await showResponseDiffSheet(context, older: older, newer: newer);
      return;
    }
    setState(() => _compareBase = entry);
    AppSnackbar.info(
      context,
      'Selected baseline (${entry.method.label} ${entry.status}). '
      'Tap a second entry to diff responses.',
    );
  }

  bool _accepts(HistoryEntry e) {
    if (!_band.matches(e.status)) return false;
    if (_method != null && e.method != _method) return false;
    final String q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return e.name.toLowerCase().contains(q) ||
        e.path.toLowerCase().contains(q) ||
        e.host.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final AsyncValue<List<HistoryEntry>> history = ref.watch(historyProvider);
    final int keepDays = ref.watch(settingsProvider).historyDays;
    final List<HistoryEntry> all = history.value ?? const <HistoryEntry>[];
    final List<HistoryEntry> shown = <HistoryEntry>[
      for (final HistoryEntry e in all) if (_accepts(e)) e,
    ];

    if (!history.isLoading && all.isEmpty) {
      return Scaffold(
        backgroundColor: c.surface,
        body: HeaderPage(
          header: AppHeader(title: 'History', onBack: () => context.pop()),
          body: CustomScrollView(
            slivers: <Widget>[
              HeaderPage.sliverGap(),
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.history_rounded,
                  title: 'Nothing sent yet',
                  message:
                      'Requests you send appear here, newest first. They are '
                      'kept on this device for $keepDays days.',
                  primaryLabel: 'New request',
                  onPrimary: () {
                    ref.read(workspaceProvider.notifier).openBlank();
                    context.push(Routes.workspace);
                  },
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: c.surface,
      body: HeaderPage(
        scrollAway: true,
        header: AppHeader(
          title: 'History',
          subtitle: _compareBase == null
              ? '${all.length} kept · $keepDays days'
              : 'Pick a second run to compare',
          onBack: () => context.pop(),
          actions: <Widget>[
            if (_compareBase != null)
              AppIconButton(
                icon: Icons.close_rounded,
                active: true,
                onPressed: () => setState(() => _compareBase = null),
                semanticLabel: 'Cancel comparison',
              )
            else if (shown.length >= 2)
              AppIconButton(
                icon: Icons.compare_arrows_rounded,
                onPressed: () => _pickCompareFor(shown.first, shown),
                semanticLabel: 'Compare two responses',
              ),
            Builder(
              builder: (BuildContext anchor) => AppIconButton(
                icon: Icons.more_horiz_rounded,
                onPressed: () => _overflow(anchor, shown),
                semanticLabel: 'More options',
              ),
            ),
          ],
        ),
        body: CustomScrollView(
          slivers: <Widget>[
            HeaderPage.searchGap(),
            HeaderSearchBar(
              child: SearchField(
                controller: _search,
                inHeaderPill: true,
                hint: 'Search URL or name',
                onChanged: (_) => setState(() {}),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                Space.screen,
                0,
                Space.screen,
                Space.md,
              ),
              sliver: SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: Space.sm,
                    children: <Widget>[
                      for (final StatusBand band in StatusBand.values)
                        PillChip(
                          label: band.label,
                          count: all
                              .where((HistoryEntry e) => band.matches(e.status))
                              .length,
                          selected: _band == band,
                          onTap: () => setState(() => _band = band),
                        ),
                      Builder(
                        builder: (BuildContext anchor) => PillChip(
                          label: _method?.label ?? 'Method',
                          icon: Icons.arrow_drop_down_rounded,
                          selected: _method != null,
                          onTap: () => _pickMethod(anchor),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (history.isLoading && all.isEmpty)
              const SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: Space.screen),
                sliver: SliverToBoxAdapter(
                  child: Delayed(
                    child: RowGroup(
                      children: <Widget>[SkeletonRow(), SkeletonRow()],
                    ),
                  ),
                ),
              )
            else if (shown.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.filter_alt_off_rounded,
                  title: 'No matches',
                  message: 'Nothing in history matches those filters.',
                  primaryLabel: 'Clear filters',
                  primaryIcon: Icons.close_rounded,
                  onPrimary: () => setState(() {
                    _band = StatusBand.all;
                    _method = null;
                    _search.clear();
                  }),
                  topPadding: 40,
                ),
              )
            else
              _GroupedSliver(
                entries: shown,
                compareBaseId: _compareBase?.id,
                onOpen: (HistoryEntry e) {
                  if (_compareBase != null) {
                    _pickCompareFor(e, shown);
                    return;
                  }
                  ref.read(workspaceProvider.notifier).openFromHistory(e);
                  context.push(Routes.workspace);
                },
                onCompare: (HistoryEntry e) => _pickCompareFor(e, shown),
                onReplay: (HistoryEntry e) async {
                  final WorkspaceController controller = ref.read(
                    workspaceProvider.notifier,
                  );
                  controller.openDraft(e.requestSnapshot);
                  if (context.mounted) await context.push<void>(Routes.workspace);
                  await controller.send();
                },
                onDelete: (HistoryEntry e) async {
                  await ref.read(historyRepositoryProvider).delete(e.id);
                  if (!context.mounted) return;
                  AppSnackbar.undo(
                    context,
                    message: 'Entry deleted',
                    onUndo: () => ref.read(historyRepositoryProvider).add(e),
                  );
                },
              ),
            const SliverToBoxAdapter(child: SizedBox(height: Space.bottomSafe)),
          ],
        ),
      ),
    );
  }

  Future<void> _pickMethod(BuildContext anchor) async {
    final String? choice = await showAppMenu<String>(
      context: anchor,
      entries: <AppMenuEntry<String>>[
        AppMenuEntry<String>(
          value: 'all',
          label: 'Any method',
          selected: _method == null,
        ),
        const AppMenuEntry<String>.divider(),
        for (final HttpMethod m in HttpMethod.values)
          AppMenuEntry<String>(
            value: m.name,
            label: m.label,
            selected: _method == m,
          ),
      ],
    );
    if (choice == null) return;
    setState(
      () => _method = choice == 'all'
          ? null
          : HttpMethod.values.firstWhere((HttpMethod m) => m.name == choice),
    );
  }

  Future<void> _overflow(BuildContext anchor, List<HistoryEntry> shown) async {
    final String? choice = await showAppMenu<String>(
      context: anchor,
      entries: <AppMenuEntry<String>>[
        if (shown.length >= 2)
          const AppMenuEntry<String>(
            value: 'diff_latest',
            label: 'Diff latest 2 runs',
            icon: Icons.compare_arrows_rounded,
          ),
        const AppMenuEntry<String>(
          value: 'analytics',
          label: 'Analytics',
          icon: Icons.bar_chart_rounded,
        ),
        const AppMenuEntry<String>(
          value: 'retention',
          label: 'How long to keep',
          icon: Icons.schedule_rounded,
        ),
        const AppMenuEntry<String>.divider(),
        const AppMenuEntry<String>(
          value: 'clear',
          label: 'Clear history',
          icon: Icons.delete_outline_rounded,
          danger: true,
        ),
      ],
    );
    if (!mounted) return;
    switch (choice) {
      case 'diff_latest':
        if (shown.length >= 2) {
          await showResponseDiffSheet(context, older: shown[1], newer: shown[0]);
        }
      case 'analytics':
        await context.push(Routes.analytics);
      case 'retention':
        await context.push(Routes.settings);
      case 'clear':
        final bool ok = await confirmDialog(
          context,
          title: 'Clear history?',
          message:
              'Every entry goes. Saved requests and folders are not '
              'touched.',
          confirmLabel: 'Clear',
        );
        if (ok) await ref.read(historyRepositoryProvider).clear();
    }
  }
}

/// Newest first, with a day header above each run.
class _GroupedSliver extends StatelessWidget {
  const _GroupedSliver({
    required this.entries,
    required this.onOpen,
    required this.onCompare,
    required this.onReplay,
    required this.onDelete,
    this.compareBaseId,
  });

  final List<HistoryEntry> entries;
  final String? compareBaseId;
  final ValueChanged<HistoryEntry> onOpen;
  final ValueChanged<HistoryEntry> onCompare;
  final ValueChanged<HistoryEntry> onReplay;
  final ValueChanged<HistoryEntry> onDelete;

  @override
  Widget build(BuildContext context) {
    final List<(String, List<HistoryEntry>)> groups =
        <(String, List<HistoryEntry>)>[];
    for (final HistoryEntry e in entries) {
      final String day = Fmt.dayLabel(e.sentAt);
      if (groups.isEmpty || groups.last.$1 != day) {
        groups.add((day, <HistoryEntry>[e]));
      } else {
        groups.last.$2.add(e);
      }
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: Space.screen),
      sliver: SliverList.builder(
        itemCount: groups.length,
        itemBuilder: (BuildContext context, int i) {
          final (String day, List<HistoryEntry> rows) = groups[i];
          return Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : Space.section),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SectionHeader(label: '$day · ${rows.length}'),
                const SizedBox(height: Space.row),
                RowGroup(
                  children: <Widget>[
                    for (final HistoryEntry e in rows)
                      Dismissible(
                        key: ValueKey<String>('hist-${e.id}'),
                        direction: DismissDirection.endToStart,
                        onDismissed: (_) => onDelete(e),
                        background: ColoredBox(
                          color: context.colors.dangerContainer,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Space.xl,
                              ),
                              child: Icon(
                                Icons.delete_outline_rounded,
                                size: IconSpec.size,
                                color: context.colors.onDangerContainer,
                              ),
                            ),
                          ),
                        ),
                        child: HistoryRow(
                          entry: e,
                          selected: e.id == compareBaseId,
                          onTap: () => onOpen(e),
                          onCompare: () => onCompare(e),
                          onReplay: () => onReplay(e),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// One history row, shared with Search.
class HistoryRow extends StatelessWidget {
  const HistoryRow({
    required this.entry,
    required this.onTap,
    this.onCompare,
    this.onReplay,
    this.selected = false,
    super.key,
  });

  final HistoryEntry entry;
  final VoidCallback onTap;
  final VoidCallback? onCompare;
  final VoidCallback? onReplay;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final (Color dot, _, _) = StatusChip.rolesFor(
      c,
      entry.status,
      arrived: entry.failure == null,
    );
    return Pressable(
      kind: PressKind.row,
      child: ColoredBox(
        color: selected ? c.primaryContainer : c.surface.withValues(alpha: 0),
        child: InkWell(
          enableFeedback: false,
          splashFactory: NoSplash.splashFactory,
          onTap: onTap,
          onLongPress: onCompare,
          child: Padding(
            padding: const EdgeInsets.only(left: Space.lg, right: Space.xs),
            child: Row(
              spacing: Space.md,
              children: <Widget>[
                MethodChip(entry.method),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.row),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: <Widget>[
                        Text.rich(
                          TextSpan(
                            children: <InlineSpan>[
                              TextSpan(
                                text: entry.host,
                                style: AppType.monoTabular.copyWith(
                                  color: c.onSurfaceVariant,
                                ),
                              ),
                              TextSpan(
                                text: entry.path,
                                style: AppType.monoTabular.copyWith(
                                  color: c.onSurface,
                                ),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text.rich(
                          TextSpan(
                            children: <InlineSpan>[
                              TextSpan(
                                text: entry.failure == null
                                    ? '${entry.status}'
                                    : 'failed',
                                style: AppType.monoLabelStrong.copyWith(
                                  color: dot,
                                ),
                              ),
                              TextSpan(
                                text: ' · ${Fmt.duration(entry.durationMs)}'
                                    ' · ${Fmt.relative(entry.sentAt)}',
                                style: AppType.monoLabel.copyWith(
                                  color: c.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
                if (onCompare != null)
                  AppIconButton(
                    icon: Icons.compare_arrows_rounded,
                    onPressed: onCompare,
                    semanticLabel: 'Compare response',
                    filled: false,
                    active: selected,
                    tint: c.iconMuted,
                  ),
                if (onReplay != null)
                  AppIconButton(
                    icon: Icons.replay_rounded,
                    onPressed: onReplay,
                    semanticLabel: 'Send this again',
                    filled: false,
                    tint: c.iconMuted,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
