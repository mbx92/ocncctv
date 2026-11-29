import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import 'finance_data.dart';
import 'finance_screen.dart' show PlStatement;

enum ReportView {
  pl('Laba rugi'),
  projects('Per proyek'),
  expenses('Pengeluaran'),
  monthly('Tren bulanan');

  const ReportView(this.label);

  final String label;
}

const _revenueColor = Accent.c500;
const _profitColor = Palette.green600;
const _lossColor = Palette.red600;

/// Laporan (sama dengan halaman Laporan di web): rentang tanggal bebas + laba rugi, per proyek,
/// pengeluaran per kategori, dan tren 12 bulan.
class ReportTab extends ConsumerStatefulWidget {
  const ReportTab({super.key});

  @override
  ConsumerState<ReportTab> createState() => _ReportTabState();
}

class _ReportTabState extends ConsumerState<ReportTab> {
  ReportView _view = ReportView.pl;

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: ref.read(reportRangeProvider),
      helpText: 'Rentang laporan',
      saveText: 'Terapkan',
    );
    if (picked != null) ref.read(reportRangeProvider.notifier).set(picked);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final range = ref.watch(reportRangeProvider);
    final preset = ReportPreset.values.where((p) {
      final r = p.range();
      return r.start == range.start && r.end == range.end;
    }).firstOrNull;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final p in ReportPreset.values)
              PillChip(
                key: Key('report-preset-${p.name}'),
                label: p.label,
                selected: preset == p,
                onTap: () => ref.read(reportRangeProvider.notifier).set(p.range()),
              ),
            OutlinedButton.icon(
              key: const Key('report-range'),
              onPressed: _pickRange,
              icon: const Icon(Icons.date_range_outlined, size: 18),
              label: Text(formatRange(range.start, range.end)),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SegmentedTabs<ReportView>(
          values: ReportView.values,
          value: _view,
          label: (v) => v.label,
          keyPrefix: 'report-view',
          height: 40,
          onChanged: (v) => setState(() => _view = v),
        ),
        const SizedBox(height: 16),
        switch (_view) {
          ReportView.pl => const _PlView(),
          ReportView.projects => const _ProjectsView(),
          ReportView.expenses => const _ExpensesView(),
          ReportView.monthly => const _MonthlyView(),
        },
        const SizedBox(height: 8),
        if (_view == ReportView.monthly)
          Text(
            'Tren selalu 12 bulan terakhir, tidak mengikuti rentang di atas.',
            style: AppFonts.sans(size: 12, color: t.textMuted),
          ),
      ],
    );
  }
}

Widget _load<T>(WidgetRef ref, AsyncValue<T> v, VoidCallback retry, Widget Function(T) build) => switch (v) {
  AsyncValue(:final error?) when !v.hasValue => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40),
    child: ErrorView(error: error, onRetry: retry),
  ),
  AsyncValue(:final value?) => build(value),
  _ => const Padding(padding: EdgeInsets.symmetric(vertical: 60), child: LoadingView()),
};

class _PlView extends ConsumerWidget {
  const _PlView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _load(ref, ref.watch(reportSummaryProvider), () => ref.invalidate(reportSummaryProvider), (p) {
      final wide = MediaQuery.sizeOf(context).width >= 1000;
      final kpis = [
        StatTile(label: 'Penjualan bersih', value: formatIDR(p.netRevenue), note: '${p.orderCount} penjualan'),
        StatTile(
          label: 'Laba kotor',
          value: formatIDR(p.grossProfit),
          note: 'margin ${formatPercent(p.grossProfitPercent)}',
        ),
        StatTile(
          label: 'Biaya operasional',
          value: formatIDR(p.operatingExpenses),
          note: 'tanpa beli stok & aset',
          color: Palette.amber800,
        ),
        StatTile(
          label: 'Laba bersih',
          value: formatIDR(p.netProfit),
          note: 'margin ${formatPercent(p.netProfitPercent)}',
          color: p.netProfit < 0 ? Palette.red700 : Palette.green700,
        ),
      ];
      return Column(
        key: const Key('report-pl'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide)
            EqualRow(children: kpis)
          else ...[
            EqualRow(children: kpis.sublist(0, 2)),
            const SizedBox(height: 16),
            EqualRow(children: kpis.sublist(2)),
          ],
          const SizedBox(height: 16),
          PlStatement(p: p, period: 'periode ini'),
        ],
      );
    });
  }
}

class _ProjectsView extends ConsumerWidget {
  const _ProjectsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    return _load(ref, ref.watch(reportProjectsProvider), () => ref.invalidate(reportProjectsProvider), (rows) {
      if (rows.isEmpty) return const _Empty('Belum ada penjualan di rentang ini.');
      final top = rows.take(8).toList();
      final maxAbs = top.map((r) => r.netMargin.abs()).fold<int>(1, math.max);
      final head = AppFonts.sans(size: 12, weight: FontWeight.w600, color: t.textMuted);
      final compact = MediaQuery.sizeOf(context).width < 1000;
      return Column(
        key: const Key('report-projects'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            title: 'Margin bersih teratas',
            child: Column(
              children: [
                for (final r in top)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        SizedBox(
                          width: compact ? 160 : 260,
                          child: Text(
                            r.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.sans(size: 13, color: t.text),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (_, c) => Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                height: 14,
                                width: math.max(2, c.maxWidth * r.netMargin.abs() / maxAbs),
                                decoration: BoxDecoration(
                                  color: r.netMargin >= 0 ? _profitColor : _lossColor,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 120,
                          child: Text(
                            formatIDR(r.netMargin),
                            textAlign: TextAlign.right,
                            style: AppFonts.mono(size: 13, color: t.text),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: t.surfaceMuted,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      Expanded(child: Text(t.label('Proyek'), style: head)),
                      if (!compact)
                        SizedBox(
                          width: 60,
                          child: Text(t.label('Jual'), textAlign: TextAlign.right, style: head),
                        ),
                      SizedBox(
                        width: 130,
                        child: Text(t.label('Revenue bersih'), textAlign: TextAlign.right, style: head),
                      ),
                      if (!compact)
                        SizedBox(
                          width: 130,
                          child: Text(t.label('Modal'), textAlign: TextAlign.right, style: head),
                        ),
                      SizedBox(
                        width: 130,
                        child: Text(t.label('Margin'), textAlign: TextAlign.right, style: head),
                      ),
                      SizedBox(
                        width: 64,
                        child: Text('%', textAlign: TextAlign.right, style: head),
                      ),
                    ],
                  ),
                ),
                for (final r in rows) ...[
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(r.name, style: AppFonts.sans(size: 14, color: t.text)),
                        ),
                        if (!compact)
                          SizedBox(
                            width: 60,
                            child: Text(
                              '${r.orders}',
                              textAlign: TextAlign.right,
                              style: AppFonts.mono(size: 13, color: t.text),
                            ),
                          ),
                        SizedBox(
                          width: 130,
                          child: Text(
                            formatIDR(r.netRevenue),
                            textAlign: TextAlign.right,
                            style: AppFonts.mono(size: 13, color: t.text),
                          ),
                        ),
                        if (!compact)
                          SizedBox(
                            width: 130,
                            child: Text(
                              formatIDR(r.cost),
                              textAlign: TextAlign.right,
                              style: AppFonts.mono(size: 13, color: t.textMuted),
                            ),
                          ),
                        SizedBox(
                          width: 130,
                          child: Text(
                            formatIDR(r.netMargin),
                            textAlign: TextAlign.right,
                            style: AppFonts.mono(
                              size: 13,
                              weight: FontWeight.w600,
                              color: r.netMargin < 0 ? Palette.red700 : Palette.green700,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 64,
                          child: Text(
                            formatPercent(r.netMarginPercent),
                            textAlign: TextAlign.right,
                            style: AppFonts.mono(size: 13, color: t.textMuted),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    });
  }
}

class _ExpensesView extends ConsumerWidget {
  const _ExpensesView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    return _load(ref, ref.watch(reportExpensesProvider), () => ref.invalidate(reportExpensesProvider), (r) {
      if (r.categories.isEmpty) return const _Empty('Belum ada pengeluaran di rentang ini.');
      final max = r.categories.first.amount == 0 ? 1 : r.categories.first.amount;
      return Column(
        key: const Key('report-expenses'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EqualRow(
            children: [
              StatTile(label: 'Total pengeluaran', value: formatIDR(r.total), note: '${r.entryCount} catatan'),
              StatTile(
                label: 'Kategori terbesar',
                value: formatIDR(r.categories.first.amount),
                note: '${r.categories.first.name} · ${r.categories.first.percent}%',
                color: Palette.amber800,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Panel(
            title: 'Per kategori',
            child: Column(
              children: [
                // Pita proporsi semua kategori (pengganti donut di web).
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    height: 14,
                    child: Row(
                      children: [
                        for (final (i, c) in r.categories.indexed)
                          if (c.amount > 0)
                            Expanded(
                              flex: math.max(1, c.amount * 1000 ~/ math.max(1, r.total)),
                              child: ColoredBox(color: c.color ?? _seriesColor(i)),
                            ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                for (final (i, c) in r.categories.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(color: c.color ?? _seriesColor(i), shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text('${c.name} · ${c.count}×', style: AppFonts.sans(size: 13, color: t.text)),
                            ),
                            Text('${c.percent}%', style: AppFonts.mono(size: 12, color: t.textMuted)),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 130,
                              child: Text(
                                formatIDR(c.amount),
                                textAlign: TextAlign.right,
                                style: AppFonts.mono(size: 13, color: t.text),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: c.amount / max,
                            minHeight: 6,
                            backgroundColor: t.surfaceMuted,
                            color: c.color ?? _seriesColor(i),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    });
  }
}

Color _seriesColor(int i) => const [
  Accent.c500,
  Palette.teal600,
  Palette.amber600,
  Palette.violet800,
  Palette.sky800,
  Palette.red600,
  InkColor.c500,
][i % 7];

class _MonthlyView extends ConsumerWidget {
  const _MonthlyView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    return _load(ref, ref.watch(reportMonthlyProvider), () => ref.invalidate(reportMonthlyProvider), (rows) {
      final head = AppFonts.sans(size: 12, weight: FontWeight.w600, color: t.textMuted);
      final compact = MediaQuery.sizeOf(context).width < 1000;
      return Column(
        key: const Key('report-monthly'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            title: 'Revenue & laba bersih — 12 bulan',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Legend(color: _revenueColor, label: 'Revenue bersih'),
                const SizedBox(width: 12),
                _Legend(color: _profitColor, label: 'Laba bersih'),
              ],
            ),
            child: SizedBox(height: 240, child: _MonthlyChart(rows: rows)),
          ),
          const SizedBox(height: 16),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: t.surfaceMuted,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      Expanded(child: Text(t.label('Bulan'), style: head)),
                      SizedBox(
                        width: 130,
                        child: Text(t.label('Revenue'), textAlign: TextAlign.right, style: head),
                      ),
                      if (!compact)
                        SizedBox(
                          width: 130,
                          child: Text(t.label('Laba kotor'), textAlign: TextAlign.right, style: head),
                        ),
                      if (!compact)
                        SizedBox(
                          width: 130,
                          child: Text(t.label('Biaya ops.'), textAlign: TextAlign.right, style: head),
                        ),
                      SizedBox(
                        width: 130,
                        child: Text(t.label('Laba bersih'), textAlign: TextAlign.right, style: head),
                      ),
                    ],
                  ),
                ),
                for (final m in rows.reversed) ...[
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${monthNamesLong[m.month.month - 1]} ${m.month.year}',
                            style: AppFonts.sans(size: 14, color: t.text),
                          ),
                        ),
                        SizedBox(
                          width: 130,
                          child: Text(
                            formatIDR(m.netRevenue),
                            textAlign: TextAlign.right,
                            style: AppFonts.mono(size: 13, color: t.text),
                          ),
                        ),
                        if (!compact)
                          SizedBox(
                            width: 130,
                            child: Text(
                              formatIDR(m.grossProfit),
                              textAlign: TextAlign.right,
                              style: AppFonts.mono(size: 13, color: t.text),
                            ),
                          ),
                        if (!compact)
                          SizedBox(
                            width: 130,
                            child: Text(
                              formatIDR(m.operatingExpenses),
                              textAlign: TextAlign.right,
                              style: AppFonts.mono(size: 13, color: t.textMuted),
                            ),
                          ),
                        SizedBox(
                          width: 130,
                          child: Text(
                            formatIDR(m.netProfit),
                            textAlign: TextAlign.right,
                            style: AppFonts.mono(
                              size: 13,
                              weight: FontWeight.w600,
                              color: m.netProfit < 0 ? Palette.red700 : Palette.green700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    });
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
      ),
      const SizedBox(width: 6),
      Text(label, style: AppFonts.sans(size: 12, color: context.tokens.textMuted)),
    ],
  );
}

/// Batang per bulan: revenue bersih (biru) dan laba bersih (hijau/merah, bisa negatif di bawah garis nol).
class _MonthlyChart extends StatelessWidget {
  const _MonthlyChart({required this.rows});

  final List<MonthReport> rows;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final maxUp = rows.fold<int>(1, (m, r) => math.max(m, math.max(r.netRevenue, r.netProfit)));
    final maxDown = rows.fold<int>(0, (m, r) => math.max(m, -math.min(0, r.netProfit)));
    return LayoutBuilder(
      builder: (context, c) {
        const labelH = 20.0;
        final plot = c.maxHeight - labelH;
        final zeroY = plot * maxUp / (maxUp + maxDown);
        double h(int v) => v.abs() / (maxUp + maxDown) * plot;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final r in rows)
              Expanded(
                child: Tooltip(
                  message:
                      '${monthNamesLong[r.month.month - 1]} ${r.month.year}\nRevenue ${formatIDR(r.netRevenue)}\nLaba ${formatIDR(r.netProfit)}',
                  child: Column(
                    children: [
                      SizedBox(
                        height: plot,
                        child: Stack(
                          children: [
                            Positioned(
                              left: 0,
                              right: 0,
                              top: zeroY,
                              child: Container(height: 1, color: t.border),
                            ),
                            Positioned(
                              left: 0,
                              right: 0,
                              top: 0,
                              height: plot,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _bar(top: zeroY - h(r.netRevenue), height: h(r.netRevenue), color: _revenueColor),
                                  const SizedBox(width: 3),
                                  _bar(
                                    top: r.netProfit >= 0 ? zeroY - h(r.netProfit) : zeroY,
                                    height: h(r.netProfit),
                                    color: r.netProfit >= 0 ? _profitColor : _lossColor,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        height: labelH,
                        child: Center(
                          child: Text(
                            '${monthNamesLong[r.month.month - 1].substring(0, 3)} ${r.month.year % 100}',
                            style: AppFonts.sans(size: 10, color: t.textMuted),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _bar({required double top, required double height, required Color color}) => Padding(
    padding: EdgeInsets.only(top: math.max(0, top)),
    child: Container(
      width: 12,
      height: math.max(height, 1),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Panel(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Text(text, style: AppFonts.sans(size: 14, color: context.tokens.textMuted)),
      ),
    ),
  );
}
