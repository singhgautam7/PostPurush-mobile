import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/models/history_entry.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/util/format.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/chips.dart';
import '../../core/widgets/section_header.dart';

enum DiffKind { same, added, removed }

class DiffLine {
  const DiffLine(this.kind, this.text);

  final DiffKind kind;
  final String text;
}

/// Computes a bounded line diff (Myers/LCS for reasonable response sizes)
/// between [leftBody] and [rightBody].
List<DiffLine> computeLineDiff(String leftBody, String rightBody) {
  final List<String> a = const LineSplitter().convert(_prettyIfJson(leftBody));
  final List<String> b = const LineSplitter().convert(_prettyIfJson(rightBody));

  if (a.length * b.length > 40000) {
    return <DiffLine>[
      for (final String l in a.take(80)) DiffLine(DiffKind.removed, l),
      for (final String r in b.take(80)) DiffLine(DiffKind.added, r),
    ];
  }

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
          : (dp[i + 1][j] >= dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1]);
    }
  }

  final List<DiffLine> out = <DiffLine>[];
  int i = 0;
  int j = 0;
  while (i < m && j < n) {
    if (a[i] == b[j]) {
      out.add(DiffLine(DiffKind.same, a[i]));
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      out.add(DiffLine(DiffKind.removed, a[i++]));
    } else {
      out.add(DiffLine(DiffKind.added, b[j++]));
    }
  }
  while (i < m) {
    out.add(DiffLine(DiffKind.removed, a[i++]));
  }
  while (j < n) {
    out.add(DiffLine(DiffKind.added, b[j++]));
  }
  return out;
}

String _prettyIfJson(String raw) {
  final String t = raw.trim();
  if (!t.startsWith('{') && !t.startsWith('[')) return raw;
  try {
    return const JsonEncoder.withIndent('  ').convert(jsonDecode(t));
  } catch (_) {
    return raw;
  }
}

/// Presents a side-by-side metadata + unified body diff between two runs.
Future<void> showResponseDiffSheet(
  BuildContext context, {
  required HistoryEntry older,
  required HistoryEntry newer,
}) {
  final List<DiffLine> diff = computeLineDiff(older.body, newer.body);
  final int added = diff.where((DiffLine d) => d.kind == DiffKind.added).length;
  final int removed = diff
      .where((DiffLine d) => d.kind == DiffKind.removed)
      .length;

  return showAppSheet<void>(
    context: context,
    title: 'Compare runs',
    subtitle: '+$added added · -$removed removed',
    expand: true,
    builder: (BuildContext context) {
      final AppColors c = context.colors;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.md,
        children: <Widget>[
          Row(
            spacing: Space.sm,
            children: <Widget>[
              Expanded(
                child: _RunBadgeCard(label: 'Baseline', entry: older),
              ),
              Expanded(
                child: _RunBadgeCard(label: 'Latest', entry: newer),
              ),
            ],
          ),
          const SectionHeader(label: 'Response body diff'),
          Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: Radii.cardR,
              border: Border.all(color: c.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (diff.isEmpty)
                  Text(
                    'Both responses have empty bodies.',
                    style: AppType.bodyMedium.copyWith(color: c.onSurfaceVariant),
                  )
                else
                  for (final DiffLine line in diff.take(250))
                    Container(
                      color: switch (line.kind) {
                        DiffKind.added => c.successContainer,
                        DiffKind.removed => c.dangerContainer,
                        DiffKind.same => null,
                      },
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.xs,
                        vertical: 2,
                      ),
                      child: Text(
                        '${switch (line.kind) {
                          DiffKind.added => '+ ',
                          DiffKind.removed => '- ',
                          DiffKind.same => '  ',
                        }}${line.text}',
                        style: AppType.monoCode.copyWith(
                          color: switch (line.kind) {
                            DiffKind.added => c.onSuccessContainer,
                            DiffKind.removed => c.onDangerContainer,
                            DiffKind.same => c.onSurfaceVariant,
                          },
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

class _RunBadgeCard extends StatelessWidget {
  const _RunBadgeCard({required this.label, required this.entry});

  final String label;
  final HistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: Radii.cardR,
        border: Border.all(color: c.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.xs,
        children: <Widget>[
          Text(
            label.toUpperCase(),
            style: AppType.sectionHeader.copyWith(color: c.onSurfaceVariant),
          ),
          Wrap(
            spacing: Space.xs,
            runSpacing: Space.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              MethodChip.auto(entry.method),
              StatusChip(
                status: entry.status,
                reasonPhrase: entry.failure == null ? '' : 'failed',
                arrived: entry.failure == null,
              ),
            ],
          ),
          Text(
            '${Fmt.duration(entry.durationMs)} · ${Fmt.bytes(entry.sizeBytes)}',
            style: AppType.monoLabel.copyWith(color: c.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
